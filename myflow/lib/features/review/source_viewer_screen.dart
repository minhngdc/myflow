import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/doc_classifier.dart';
import '../../domain/models.dart';
import '../../domain/shift_parser.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../capture/capture_actions.dart';
import '../groups/swap_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
import 'review_screen.dart';

/// Ảnh gốc và bảng ca (màn 5): mọi mục đều trỏ về nguồn. Ảnh hiện khung vùng chữ đã đọc.
/// Với bảng ca, người dùng chạm vào tên mình; app chỉ lấy đúng hàng đó rồi đổi mã ca sang giờ (A6).
class SourceViewerScreen extends ConsumerStatefulWidget {
  const SourceViewerScreen({super.key, required this.sourceId, this.highlightBox, this.shiftMode = false});
  final String sourceId;
  final List<double>? highlightBox;
  final bool shiftMode;

  @override
  ConsumerState<SourceViewerScreen> createState() => _SourceViewerScreenState();
}

class _SourceViewerScreenState extends ConsumerState<SourceViewerScreen> {
  SourceDoc? _src;
  List<Extraction> _extractions = const [];
  bool _loaded = false;
  bool _shiftTab = false;
  int? _row;
  late final TextEditingController _ocr = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ocr.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = await ref.read(repoProvider.future);
    final s = await repo.getSource(widget.sourceId);
    final xs = s == null ? <Extraction>[] : await repo.extractionsOf(s.id);
    if (!mounted) return;
    setState(() {
      _src = s;
      _extractions = xs;
      _loaded = true;
      _ocr.text = s?.ocrText ?? '';
      _shiftTab = widget.shiftMode || s?.docType == DocType.shift.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ảnh gốc')),
      body: !_loaded
          ? const LoadingView()
          : _src == null
              ? const EmptyState(icon: LucideIcons.imageOff, title: 'Không tìm thấy nguồn')
              : async.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(e),
                  data: (data) => _body(context, data, _src!),
                ),
    );
  }

  Widget _body(BuildContext context, AppData data, SourceDoc src) {
    final parser = ShiftTableParser(codes: data.shiftCodes);
    final table = src.blocks.isEmpty ? null : parser.table(src.blocks, src.anchorAt);
    final canShift = table != null && table.$2.isNotEmpty;
    final showShift = _shiftTab && canShift;
    return FlowList(bottom: 32, children: [
      if (canShift)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FlowSegmented<bool>(
            values: const [false, true],
            labels: const ['Ảnh và chữ đã đọc', 'Bảng ca làm'],
            selected: showShift,
            onChanged: (v) => setState(() => _shiftTab = v),
          ),
        ),
      if (showShift) ..._shift(context, data, src, parser, table) else ..._image(context, data, src),
    ]);
  }

  // ---------------- Ảnh và chữ ----------------
  List<Widget> _image(BuildContext context, AppData data, SourceDoc src) {
    final uri = src.uri;
    final hasFile = uri != null && File(uri).existsSync();
    final type = docTypeFromName(src.docType);
    final made = <Widget>[
      for (final e in data.events.where((e) => e.sourceId == src.id))
        ListRow(
          lead: LeadIcon(e.weekly ? LucideIcons.calendarSync : kindIcon(e.kind), tone: kindTone(e.kind)),
          title: e.title,
          subtitle: e.weekly
              ? 'Lặp hằng tuần · ${weekdayName(e.start)} ${hm(e.start)}'
              : '${weekdayName(e.start)} ${dm(e.start)} ${hm(e.start)}',
          chevron: true,
          onTap: () => pushScreen(context, EventDetailScreen(eventId: e.id)),
        ),
      for (final x in data.exceptions.where((x) => x.sourceId == src.id))
        ListRow(
          lead: const LeadIcon(LucideIcons.refreshCw, tone: Tone.suggest),
          title: '${x.action == 'cancel' ? 'Nghỉ' : x.action == 'extra' ? 'Học bù' : 'Dời'} buổi ${dm(x.originalDate)}',
          subtitle: 'Dòng ngoại lệ đã ghi',
          chevron: true,
          onTap: () => pushScreen(context, EventDetailScreen(eventId: x.eventId)),
        ),
      for (final t in data.tasks.where((t) => t.sourceId == src.id))
        ListRow(
          lead: const LeadIcon(LucideIcons.clipboardList, tone: Tone.deadline),
          title: t.title,
          subtitle: t.due == null ? 'Việc' : 'Hạn ${weekdayName(t.due!)} ${dm(t.due!)} ${hm(t.due!)}',
        ),
      for (final x in _extractions.where((x) => x.state == 'pending'))
        ListRow(
          lead: const LeadIcon(LucideIcons.circleQuestionMark, tone: Tone.deadline),
          title: (x.payload['title'] ?? x.payload['event_title'] ?? 'Mục') as String,
          subtitle: 'Đang chờ trong hộp duyệt',
          chevron: true,
          onTap: () => pushScreen(context, const ReviewScreen()),
        ),
    ];
    return [
      if (hasFile)
        _ImageWithBoxes(path: uri, blocks: src.blocks, highlightBox: widget.highlightBox)
      else if (src.blocks.isNotEmpty)
        _BlocksCanvas(blocks: src.blocks, highlightBox: widget.highlightBox)
      else
        FlowCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Chữ được chia sẻ', icon: LucideIcons.messageCircle),
            const SizedBox(height: 6),
            Text(src.ocrText, style: const TextStyle(fontSize: 13.5)),
          ]),
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        ToneChip('${src.kind == 'text' ? 'Nhận' : 'Chụp'} ${dm(src.anchorAt)} ${hm(src.anchorAt)}',
            icon: LucideIcons.image),
        ToneChip('${docTypeLabel(type)} · ${src.typeConf.toStringAsFixed(2).replaceAll('.', ',')}', tone: Tone.suggest),
        if (src.blocks.isNotEmpty) ToneChip('${src.blocks.length} khung chữ'),
        if (widget.highlightBox != null) const ToneChip('Khung đỏ: mục đang duyệt', tone: Tone.alert),
      ]),
      if (made.isNotEmpty) ...[
        const SectionHeader('Đã tạo từ nguồn này'),
        ListGroup(children: made),
      ],
      const SectionHeader('Chữ đã đọc (sửa được)'),
      TextField(
        controller: _ocr,
        minLines: 4,
        maxLines: 10,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () async {
            await runCapture(context, ref, texts: [_ocr.text]);
          },
          icon: const Icon(LucideIcons.refreshCw),
          label: const Text('Đọc lại chữ đã sửa'),
        ),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: src.blocks.map((b) => b.toJson()).toList().toString()));
            if (context.mounted) showFlowSnack(context, 'Đã chép dữ liệu OCR (khung chữ JSON).');
          },
          icon: const Icon(LucideIcons.copy),
          label: const Text('Chép dữ liệu OCR'),
        ),
      ]),
    ];
  }

  // ---------------- Bảng ca ----------------
  List<Widget> _shift(BuildContext context, AppData data, SourceDoc src, ShiftTableParser parser,
      (List<ShiftColumn>, List<ShiftRow>) table) {
    final p = context.flow;
    final (cols, rows) = table;
    final suggest = parser.findRowByName(rows, data.myName);
    final row = _row;
    final slots = row == null ? <ShiftSlot>[] : parser.parseRow(cols, rows[row]);
    final place = parser.headerLabel(src.blocks, src.anchorAt);
    final occ = data.occurrences(slots.isEmpty ? DateTime.now() : slots.first.start.subtract(const Duration(days: 1)),
        slots.isEmpty ? DateTime.now() : slots.last.end.add(const Duration(days: 1)));
    Occurrence? clashOf(ShiftSlot s) {
      for (final o in occ) {
        if (o.event.kind == EventKind.shift) continue;
        if (o.start.isBefore(s.end) && s.start.isBefore(o.end)) return o;
      }
      return null;
    }

    final clashDays = {
      for (final s in slots)
        if (clashOf(s) != null) s.date
    };
    final codes = data.shiftCodes.codes.entries.toList();
    TextStyle cellStyle(bool picked, bool clash) => TextStyle(
          fontSize: 12,
          fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
          color: clash ? const Color(0xFFB23232) : (picked ? const Color(0xFF1D3F8A) : const Color(0xFF26303D)),
        );
    return [
      NoteBox.text('Chạm vào tên của bạn trong bảng. App chỉ lấy đúng hàng đó, không lưu ca của người khác.',
          icon: LucideIcons.pointer),
      const SizedBox(height: 10),
      if (suggest != null && row == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PillButton(
            label: 'Gợi ý: hàng “${rows[suggest].label}”',
            icon: LucideIcons.userSearch,
            onTap: () => setState(() => _row = suggest),
          ),
        ),
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
              border: Border.all(color: p.line), borderRadius: BorderRadius.circular(14), color: Colors.white),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const FixedColumnWidth(44),
              columnWidths: const {0: FixedColumnWidth(96)},
              border: TableBorder.all(color: const Color(0xFFE1E5EC)),
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFF1F4F9)),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(place ?? 'Tên',
                          maxLines: 2,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF26303D))),
                    ),
                    for (final c in cols)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('${_short(c.date)}\n${c.date.day}',
                            textAlign: TextAlign.center,
                            style:
                                const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF26303D))),
                      ),
                  ],
                ),
                for (var i = 0; i < rows.length; i++)
                  TableRow(
                    decoration: BoxDecoration(color: i == row ? const Color(0xFFE3ECFD) : null),
                    children: [
                      _tapCell(
                          i,
                          rows[i].label,
                          TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: i == row ? const Color(0xFF1D3F8A) : const Color(0xFF26303D)),
                          left: true),
                      for (var c = 0; c < cols.length; c++)
                        Container(
                          color: i == row &&
                                  clashDays.contains(cols[c].date) &&
                                  data.shiftCodes.lookup(rows[i].cells[c]) != null
                              ? const Color(0xFFFBE3E3)
                              : null,
                          child: _tapCell(
                              i,
                              rows[i].cells[c].isEmpty ? '–' : rows[i].cells[c],
                              cellStyle(
                                  i == row,
                                  i == row &&
                                      clashDays.contains(cols[c].date) &&
                                      data.shiftCodes.lookup(rows[i].cells[c]) != null)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final e in codes)
          Text('${e.key} ${_hm(e.value[0])}–${_hm(e.value[1])}', style: TextStyle(fontSize: 12, color: p.ink2)),
        TextButton(
            onPressed: () => pushScreen(context, const SettingsScreen(focusShiftCodes: true)),
            child: const Text('Sửa bảng mã ca')),
      ]),
      if (row == null)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: Muted('Chưa chọn hàng nào.')))
      else ...[
        SectionHeader('Ca của ${rows[row].label} · ${slots.length} ca'),
        if (slots.isEmpty)
          NoteBox.text('Hàng này không có ô nào khớp bảng mã ca. Kiểm tra lại bảng mã ca.', icon: LucideIcons.info)
        else
          ListGroup(children: [
            for (final s in slots)
              () {
                final c = clashOf(s);
                return ListRow(
                  lead: LeadIcon(c == null ? LucideIcons.coffee : LucideIcons.triangleAlert,
                      tone: c == null ? Tone.shift : Tone.alert),
                  title: '${weekdayName(s.date)} ${dm(s.date)} · ${_label(s)}',
                  subtitle: '${_hm(s.startMin)}–${_hm(s.endMin)}${c == null ? '' : ''}',
                  subtitleWidget: c == null
                      ? null
                      : Text('Trùng ${c.event.title} ${hm(c.start)}–${hm(c.end)}',
                          style: TextStyle(fontSize: 12.5, color: p.strong(Tone.alert))),
                  trailing: c == null
                      ? null
                      : ToneButton(
                          label: 'Nhờ đổi',
                          tone: Tone.alert,
                          soft: true,
                          small: true,
                          onPressed: () =>
                              pushScreen(context, SwapScreen(slotStart: s.start, slotEnd: s.end, slotTitle: _label(s))),
                        ),
                );
              }(),
          ]),
        const SizedBox(height: 12),
        ToneButton(
          label: 'Thêm ${slots.length} ca vào lịch',
          icon: LucideIcons.calendarCheck,
          expand: true,
          onPressed: slots.isEmpty
              ? null
              : () async {
                  final n = await ref.read(captureProvider).addShifts(slots, sourceId: src.id, place: place);
                  if (!context.mounted) return;
                  showFlowSnack(
                    context,
                    n == 0
                        ? 'Các ca này đã có trong lịch.'
                        : 'Đã thêm $n ca.${clashDays.isEmpty ? '' : ' Ngày trùng giờ được tô đỏ trên Lịch.'}',
                    action: 'Xem lịch',
                    onAction: () {
                      ref.read(homeTabProvider.notifier).go(1);
                      Navigator.popUntil(context, (r) => r.isFirst);
                    },
                  );
                },
        ),
      ],
    ];
  }

  Widget _tapCell(int row, String text, TextStyle style, {bool left = false}) => InkWell(
        onTap: () {
          setState(() => _row = row);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Text(text, textAlign: left ? TextAlign.left : TextAlign.center, style: style),
        ),
      );

  static String _hm(int m) => '${two(m ~/ 60)}:${two(m % 60)}';
  static String _short(DateTime d) => const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'][d.weekday - 1];
  static String _label(ShiftSlot s) =>
      s.startMin < 11 * 60 ? 'Ca sáng' : (s.startMin < 17 * 60 ? 'Ca chiều' : 'Ca tối');
}

/// Dựng lại "ảnh" từ khung chữ khi không còn file ảnh (dữ liệu mẫu, ảnh đã xoá).
class _BlocksCanvas extends StatelessWidget {
  const _BlocksCanvas({required this.blocks, this.highlightBox});
  final List<OcrBlock> blocks;
  final List<double>? highlightBox;

  @override
  Widget build(BuildContext context) {
    final w = blocks.map((b) => b.right).reduce((a, b) => a > b ? a : b) + 12;
    final h = blocks.map((b) => b.bottom).reduce((a, b) => a > b ? a : b) + 12;
    return LayoutBuilder(builder: (context, c) {
      final scale = c.maxWidth / w;
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.flow.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: c.maxWidth,
          height: h * scale,
          child: CustomPaint(painter: _BoxPainter(blocks, scale, highlightBox, drawText: true)),
        ),
      );
    });
  }
}

class _ImageWithBoxes extends StatefulWidget {
  const _ImageWithBoxes({required this.path, required this.blocks, this.highlightBox});
  final String path;
  final List<OcrBlock> blocks;
  final List<double>? highlightBox;

  @override
  State<_ImageWithBoxes> createState() => _ImageWithBoxesState();
}

class _ImageWithBoxesState extends State<_ImageWithBoxes> {
  Size? _size;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await File(widget.path).readAsBytes();
    final img = await decodeImageFromList(bytes);
    if (mounted) setState(() => _size = Size(img.width.toDouble(), img.height.toDouble()));
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    if (size == null) return const SizedBox(height: 200, child: LoadingView());
    return LayoutBuilder(builder: (context, c) {
      final scale = c.maxWidth / size.width;
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: c.maxWidth,
          height: size.height * scale,
          child: Stack(children: [
            Positioned.fill(child: Image.file(File(widget.path), fit: BoxFit.fill)),
            Positioned.fill(child: CustomPaint(painter: _BoxPainter(widget.blocks, scale, widget.highlightBox))),
          ]),
        ),
      );
    });
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.blocks, this.scale, this.highlightBox, {this.drawText = false});
  final List<OcrBlock> blocks;
  final double scale;
  final List<double>? highlightBox;
  final bool drawText;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = FlowColors.suggest.withValues(alpha: 0.12);
    final stroke = Paint()
      ..color = FlowColors.suggest
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final b in blocks) {
      final r = Rect.fromLTRB(b.left * scale, b.top * scale, b.right * scale, b.bottom * scale);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), fill);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), stroke);
      if (drawText) {
        final tp = TextPainter(
          text: TextSpan(
              text: b.text,
              style: TextStyle(
                  fontSize: (b.height * scale * 0.62).clamp(6, 14).toDouble(),
                  color: const Color(0xFF26303D),
                  fontFamily: flowFont)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: (r.width - 4).clamp(4, double.infinity).toDouble());
        tp.paint(canvas, Offset(r.left + 2, r.top + (r.height - tp.height) / 2));
      }
    }
    final box = highlightBox;
    if (box != null && box.length == 4) {
      final highlight = Rect.fromLTRB(box[0] * scale, box[1] * scale, box[2] * scale, box[3] * scale);
      final paint = Paint()
        ..color = FlowColors.alert
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawRRect(RRect.fromRectAndRadius(highlight, const Radius.circular(6)), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter old) =>
      old.blocks != blocks || old.scale != scale || old.highlightBox != highlightBox || old.drawText != drawText;
}
