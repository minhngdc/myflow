import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/dataset_eval.dart';
import '../../domain/doc_classifier.dart';
import '../../domain/doc_understanding.dart';
import '../../domain/models.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../services/ocr_service.dart';
import '../../state/providers.dart';
import '../../services/picker_service.dart';
import '../widgets/ui.dart';

/// Kiểm tra OCR bằng bộ ảnh mẫu (gate G1, RQ1). Ảnh và nhãn nằm trong docs/dataset, được đóng gói kèm bản thử.
/// Mọi thứ chạy trên máy: đọc chữ bằng ML Kit, đoán loại ảnh, rồi so từng trường với nhãn.
class OcrCheckScreen extends ConsumerStatefulWidget {
  const OcrCheckScreen({super.key});

  static const labelsAsset = 'docs/dataset/label/labels.csv';
  static const imagePrefix = 'docs/dataset/label/';

  @override
  ConsumerState<OcrCheckScreen> createState() => _OcrCheckScreenState();
}

class _OcrCheckScreenState extends ConsumerState<OcrCheckScreen> {
  List<LabelRow> _labels = const [];
  List<String> _assets = const [];
  final List<ImageEval> _results = [];
  final Map<String, String> _texts = {};
  String _split = 'all';
  bool _running = false;
  String? _error;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final csv = await rootBundle.loadString(OcrCheckScreen.labelsAsset);
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest
          .listAssets()
          .where((a) => a.startsWith(OcrCheckScreen.imagePrefix) && a.toLowerCase().endsWith('.png'))
          .toList()
        ..sort((a, b) => p.basename(a).compareTo(p.basename(b)));
      if (!mounted) return;
      setState(() {
        _labels = parseLabels(csv);
        _assets = assets.where((a) => _labels.any((l) => l.file == p.basename(a))).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Chưa có bộ ảnh mẫu trong bản build này ($e).');
    }
  }

  List<String> get _selected => _assets.where((a) {
        if (_split == 'all') return true;
        final rows = _labels.where((l) => l.file == p.basename(a));
        return rows.isNotEmpty && rows.first.split == _split;
      }).toList();

  Future<void> _run() async {
    final list = _selected;
    if (list.isEmpty) return;
    setState(() {
      _running = true;
      _results.clear();
      _texts.clear();
      _done = 0;
    });
    final ocr = OcrService();
    final classifier = DocClassifier();
    final data = await ref.read(appDataProvider.future);
    final understanding = DocUnderstanding(VnDateTimeParser(periods: data.periods));
    final tmp = await getTemporaryDirectory();
    try {
      for (final a in list) {
        if (!mounted) return;
        final name = p.basename(a);
        final file = File(p.join(tmp.path, 'g1_$name'));
        await file.writeAsBytes((await rootBundle.load(a)).buffer.asUint8List());
        final watch = Stopwatch()..start();
        String text;
        List<OcrBlock> blocks = const [];
        try {
          final r = await ocr.read(file.path);
          text = r.text;
          blocks = r.blocks;
        } catch (e) {
          text = '';
        }
        final rows = _labels.where((l) => l.file == name).toList();
        final cls = classifier.classify(text);
        final anchor = rows.map((r) => r.anchorAt).whereType<DateTime>().firstOrNull ?? DateTime(2026, 10, 15, 10, 20);
        final items = understanding.extract(text: text, blocks: blocks, type: cls.type, anchor: anchor);
        watch.stop();
        final eval = evaluateImage(
          file: name,
          ocrText: text,
          rows: rows,
          classification: cls,
          millis: watch.elapsedMilliseconds,
          items: items,
        );
        if (!mounted) return;
        setState(() {
          _results.add(eval);
          _texts[name] = text;
          _done++;
        });
      }
    } finally {
      await ocr.dispose();
      if (mounted) setState(() => _running = false);
    }
  }

  /// Kiểm tra camera: chụp một ảnh, xem chữ đọc được và loại ảnh. Không lưu gì.
  Future<void> _cameraCheck() async {
    String? path;
    try {
      path = await PickerService().takePhoto();
    } catch (_) {
      if (mounted) showFlowSnack(context, 'Chưa mở được camera. Kiểm tra quyền Camera trong cài đặt máy.');
      return;
    }
    if (path == null || !mounted) return;
    final ocr = OcrService();
    try {
      final watch = Stopwatch()..start();
      final r = await ocr.read(path);
      watch.stop();
      final cls = DocClassifier().classify(r.text);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (_, scroll) =>
              ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Text('Ảnh vừa chụp', style: ctx.text.titleLarge),
            Muted('${r.blocks.length} dòng chữ · ${watch.elapsedMilliseconds} ms · ${docTypeLabel(cls.type)} '
                '${cls.confidence.toStringAsFixed(2).replaceAll('.', ',')}'),
            const SizedBox(height: 12),
            CodeBox(r.text.isEmpty ? '(không đọc được chữ nào)' : r.text, mono: false),
            const SizedBox(height: 8),
            const Muted('Không lưu ảnh hay chữ. Muốn đưa vào lịch thì dùng nút Chụp ở thanh dưới.', size: 12.5),
          ]),
        ),
      );
    } catch (e) {
      if (mounted) showFlowSnack(context, 'Không đọc được ảnh: $e');
    } finally {
      await ocr.dispose();
    }
  }

  String _pct(double v) => '${(v * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final summary = EvalSummary(_results);
    final pal = context.flow;
    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm tra OCR')),
      body: FlowList(bottom: 32, children: [
        const NoteBox(
          icon: LucideIcons.flaskConical,
          child: Text(
              'Đọc từng ảnh mẫu bằng ML Kit ngay trên máy, rồi so với nhãn trong docs/dataset/label/labels.csv: '
              'loại ảnh có đoán đúng không, tên môn, phòng, giờ, hạn có đọc ra đúng dấu không, và mục đưa vào hộp duyệt '
              'có đúng ngày giờ không.'),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          NoteBox.text(_error!, icon: LucideIcons.circleAlert, tone: Tone.alert)
        else ...[
          FlowSegmented<String>(
            values: const ['all', 'dev', 'test'],
            labels: const ['Tất cả', 'Ảnh dev (2/3)', 'Ảnh giữ riêng (1/3)'],
            selected: _split,
            onChanged: _running ? (_) {} : (v) => setState(() => _split = v),
          ),
          const SizedBox(height: 8),
          Muted('${_selected.length} ảnh có trong bản build · ${_labels.length} dòng nhãn', size: 12.5),
          const SizedBox(height: 10),
          ToneButton(
            label: _running ? 'Đang đọc ${_done + 1}/${_selected.length}…' : 'Chạy kiểm tra',
            icon: LucideIcons.play,
            expand: true,
            onPressed: _running || _selected.isEmpty ? null : _run,
          ),
          if (_running) ...[
            const SizedBox(height: 10),
            FlowBar(value: _selected.isEmpty ? 0 : _done / _selected.length),
          ],
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _running ? null : _cameraCheck,
          icon: const Icon(LucideIcons.camera, size: 18),
          label: const Text('Thử camera: chụp một ảnh, xem chữ đọc được'),
        ),
        if (_results.isNotEmpty) ...[
          const SectionHeader('Kết quả'),
          Row(children: [
            Expanded(child: StatTile(value: _pct(summary.typeRate), label: 'Đoán đúng loại', tone: Tone.klass)),
            const SizedBox(width: 8),
            Expanded(child: StatTile(value: _pct(summary.exactRate), label: 'Chữ đúng dấu', tone: Tone.group)),
            const SizedBox(width: 8),
            Expanded(child: StatTile(value: _pct(summary.looseRate), label: 'Đúng khi bỏ dấu', tone: Tone.deadline)),
          ]),
          const SizedBox(height: 8),
          StatTile(
              value: '${summary.eventsFound}/${summary.eventsExpected}',
              label: 'Mục ra đúng ngày giờ (${_pct(summary.eventRate)})',
              tone: Tone.suggest),
          const SizedBox(height: 8),
          Muted(
              '${summary.typeOk}/${summary.images} ảnh đúng loại · ${summary.exact}/${summary.fields} trường đúng dấu · '
              'trung bình ${summary.avgMillis} ms mỗi ảnh',
              size: 12.5),
          const SizedBox(height: 10),
          FlowCard(
            child: Column(children: [
              for (final e in summary.byType.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text(docTypeLabel(e.key), style: const TextStyle(fontWeight: FontWeight.w700))),
                    Text('${e.value.$1}/${e.value.$2}',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: e.value.$1 == e.value.$2 ? pal.strong(Tone.group) : pal.strong(Tone.alert))),
                  ]),
                ),
            ]),
          ),
          const SectionHeader('Từng ảnh'),
          ListGroup(inset: 64, children: [
            for (final e in _results)
              ListRow(
                lead: LeadIcon(e.typeOk ? LucideIcons.check : LucideIcons.x, tone: e.typeOk ? Tone.group : Tone.alert),
                title: e.file,
                subtitle: '${docTypeLabel(e.predicted)}${e.typeOk ? '' : ' (nhãn: ${docTypeLabel(e.expected)})'} · '
                    '${e.exact}/${e.fields.length} đúng dấu'
                    '${e.itemsExpected == 0 ? '' : ' · ${e.itemsFound}/${e.itemsExpected} mục đúng giờ'} · ${e.millis} ms',
                chevron: true,
                onTap: () => _details(e),
              ),
          ]),
          const SizedBox(height: 10),
          const Muted(
              'Ngưỡng đạt G1 do nhóm tự đặt. Nếu G1 trượt: chuyển trọng tâm sang chữ chia sẻ và gõ nhanh; '
              'ảnh vẫn nhận nhưng luôn qua màn sửa.',
              size: 12.5),
        ],
      ]),
    );
  }

  void _details(ImageEval e) {
    final pal = context.flow;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, scroll) =>
            ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(e.file, style: ctx.text.titleLarge),
          Muted('Đoán: ${docTypeLabel(e.predicted)} ${e.confidence.toStringAsFixed(2).replaceAll('.', ',')} · '
              'nhãn: ${docTypeLabel(e.expected)} · ${e.split == 'test' ? 'ảnh giữ riêng' : 'ảnh dev'}'),
          const SizedBox(height: 10),
          ListGroup(children: [
            for (final f in e.fields)
              ListRow(
                dense: true,
                lead: Icon(
                  switch (f.hit) {
                    FieldHit.exact => LucideIcons.circleCheck,
                    FieldHit.loose => LucideIcons.circleDot,
                    FieldHit.missing => LucideIcons.circleX,
                  },
                  size: 20,
                  color: switch (f.hit) {
                    FieldHit.exact => pal.strong(Tone.group),
                    FieldHit.loose => pal.strong(Tone.deadline),
                    FieldHit.missing => pal.strong(Tone.alert),
                  },
                ),
                title: '${f.name}: ${f.expected}',
                subtitle: switch (f.hit) {
                  FieldHit.exact => 'Đọc đúng',
                  FieldHit.loose => 'Chỉ đúng khi bỏ dấu',
                  FieldHit.missing => 'Không thấy trong chữ đọc được',
                },
              ),
          ]),
          if (e.items.isNotEmpty) ...[
            const SectionHeader('Mục trích được'),
            ListGroup(children: [
              for (final x in e.items)
                ListRow(
                  dense: true,
                  title: x.title,
                  subtitle: '${eventKindLabel(x.kind)} · ${dmy(x.start)} ${hm(x.start)}'
                      '${x.end == null ? '' : '–${hm(x.end!)}'}${x.location == null ? '' : ' · ${x.location}'}',
                ),
            ]),
          ],
          const SectionHeader('Chữ ML Kit đọc được'),
          CodeBox((_texts[e.file] ?? '').isEmpty ? '(trống)' : _texts[e.file]!, mono: false),
        ]),
      ),
    );
  }
}
