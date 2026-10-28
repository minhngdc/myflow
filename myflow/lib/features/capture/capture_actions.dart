import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../domain/doc_classifier.dart';
import '../../services/picker_service.dart';
import '../../state/providers.dart';
import '../change/change_screen.dart';
import '../groups/groups_screen.dart';
import '../review/review_screen.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'capture_controller.dart';
import 'quick_add_sheet.dart';

/// Bảng "Thêm vào lịch" của nút Chụp: các cửa vào đều do người dùng chủ động (V1–V3, H1).
Future<void> showCaptureSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      Widget item(IconData icon, Tone tone, String title, String sub,
              VoidCallback onTap) =>
          ListRow(
            lead: LeadIcon(icon, tone: tone),
            title: title,
            subtitle: sub,
            chevron: true,
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Thêm vào lịch', style: ctx.text.titleLarge),
              const SizedBox(height: 4),
              const Muted(
                  'Mẹo: từ Zalo hay Ảnh, bấm Chia sẻ → MyFlow là nhanh nhất.'),
              const SizedBox(height: 12),
              ListGroup(inset: 66, children: [
                item(
                    LucideIcons.camera,
                    Tone.klass,
                    'Chụp ảnh',
                    'Thời khoá biểu in, bảng ca dán tường, poster',
                    () => takePhotoAndCapture(context, ref)),
                item(
                    LucideIcons.images,
                    Tone.klass,
                    'Chọn ảnh',
                    'Ảnh chụp màn hình, vé, tin giao hàng · Photo Picker',
                    () => pickAndCapture(context, ref)),
                item(
                    LucideIcons.keyboard,
                    Tone.event,
                    'Gõ nhanh',
                    '“mai 7h tối họp nhóm ở thư viện”',
                    () => showQuickAddSheet(context, ref)),
                item(
                    LucideIcons.mic,
                    Tone.group,
                    'Nói nhanh',
                    'Nói một câu có ngày giờ · giữ nút Chụp cũng được',
                    () => showQuickAddSheet(context, ref, voice: true)),
                item(
                    LucideIcons.clipboardPaste,
                    Tone.suggest,
                    'Dán tin đổi lịch',
                    'Chữ chép từ nhóm lớp, nhóm ca',
                    () => pushScreen(context, const ChangeScreen())),
                item(
                    LucideIcons.scanLine,
                    Tone.group,
                    'Quét mã của bạn',
                    'Mã mời Hỏi giờ, câu trả lời, mã giờ rảnh',
                    () => scanAndHandle(context, ref)),
              ]),
            ],
          ),
        ),
      );
    },
  );
}

/// Chụp ảnh bằng camera rồi đưa vào luồng đọc.
Future<void> takePhotoAndCapture(BuildContext context, WidgetRef ref) async {
  String? path;
  try {
    path = await PickerService().takePhoto();
  } catch (_) {
    if (context.mounted) {
      showFlowSnack(context,
          'Chưa mở được camera. Kiểm tra quyền Camera trong cài đặt máy.');
    }
    return;
  }
  if (path == null || !context.mounted) return;
  await runCapture(context, ref, images: [path]);
}

/// Chọn nhiều ảnh qua Photo Picker rồi đưa vào luồng đọc.
Future<void> pickAndCapture(BuildContext context, WidgetRef ref) async {
  final paths = await PickerService().pickImages();
  if (paths.isEmpty || !context.mounted) return;
  await runCapture(context, ref, images: paths);
}

class _Job {
  const _Job({this.image, this.text});
  final String? image;
  final String? text;
}

/// Mở bảng "Đang đọc" và chạy đọc ảnh/chữ trên máy.
Future<void> runCapture(BuildContext context, WidgetRef ref,
    {List<String> images = const [], List<String> texts = const []}) async {
  final jobs = [
    for (final p in images) _Job(image: p),
    for (final t in texts) _Job(text: t)
  ];
  if (jobs.isEmpty) return;
  final navigator = Navigator.of(context);
  final reading = ref.read(readingProvider.notifier)..set(true);
  _ReadingResult? next;
  try {
    next = await showModalBottomSheet<_ReadingResult>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) =>
          _ReadingSheet(jobs: jobs, capture: ref.read(captureProvider)),
    );
  } finally {
    reading.set(false);
  }
  final result = next;
  if (result == null) return;
  final shift = result.shiftSourceId;
  if (shift != null) {
    navigator.push(MaterialPageRoute(
        builder: (_) => SourceViewerScreen(sourceId: shift, shiftMode: true)));
  } else if (result.review) {
    navigator.push(MaterialPageRoute(builder: (_) => const ReviewScreen()));
  }
}

class _ReadingResult {
  const _ReadingResult({this.review = false, this.shiftSourceId});
  final bool review;
  final String? shiftSourceId;
}

class _ReadingSheet extends StatefulWidget {
  const _ReadingSheet({required this.jobs, required this.capture});
  final List<_Job> jobs;
  final CaptureController capture;

  @override
  State<_ReadingSheet> createState() => _ReadingSheetState();
}

class _ReadingSheetState extends State<_ReadingSheet> {
  static const _titles = [
    'Đọc chữ tiếng Việt',
    'Đoán loại ảnh',
    'Tìm nội dung',
    'Đối chiếu với lịch đã có'
  ];
  final List<String> _details = ['', '', '', ''];
  int _step = 0;
  int _job = 0;
  bool _done = false;
  int _items = 0;
  String? _shiftSource;
  final List<String> _errors = [];
  String _typeLabel = '';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    for (var i = 0; i < widget.jobs.length; i++) {
      if (!mounted) return;
      setState(() {
        _job = i;
        _step = 0;
        for (var k = 0; k < 4; k++) {
          _details[k] = '';
        }
      });
      final j = widget.jobs[i];
      void onStep(CaptureStep s, String d) {
        if (!mounted) return;
        setState(() {
          final idx = s == CaptureStep.done ? 4 : s.index;
          if (idx < 4) _details[idx] = d;
          _step = idx >= _step ? (s == CaptureStep.done ? 4 : idx) : _step;
        });
      }

      try {
        final r = j.image != null
            ? await widget.capture.fromImage(j.image!, onStep: onStep)
            : await widget.capture.fromText(j.text!, onStep: onStep);
        _step = 4;
        _items += r.items;
        _typeLabel = docTypeLabel(r.type);
        if (r.shiftTable) _shiftSource = r.sourceId;
      } catch (_) {
        _errors.add(j.image != null
            ? 'Ảnh ${i + 1}: chưa đọc được. Hãy chọn lại ảnh hoặc chụp rõ chữ hơn.'
            : 'Chữ chia sẻ: chưa xử lý được. Hãy thử lại hoặc nhập từng thay đổi.');
      }
    }
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final multi = widget.jobs.length > 1;
    final isText = widget.jobs[_job].text != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (MascotScope.of(context))
              Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  child: KitSticker(
                    !_done
                        ? Sticker.processing
                        : (_errors.isNotEmpty && _items == 0
                            ? Sticker.retryError
                            : (_items == 0 && _shiftSource == null
                                ? Sticker.noData
                                : Sticker.success)),
                    key: ValueKey('$_done${_items == 0}'),
                    size: 112,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Text(
                _done
                    ? (_items == 0 && _shiftSource == null
                        ? 'Mình chưa đọc ra mục nào'
                        : 'Đọc xong rồi nè')
                    : (isText ? 'Để mình đọc xíu…' : 'Để mình đọc ảnh xíu…'),
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 2),
            Muted(
                multi
                    ? '${isText ? 'Mục' : 'Ảnh'} ${_job + 1}/${widget.jobs.length} · trên máy, không cần mạng'
                    : 'Trên máy, không cần mạng',
                size: 13),
            const SizedBox(height: 12),
            for (var k = 0; k < 4; k++) _stepRow(p, k, isText),
            if (!_done) ...[
              const SizedBox(height: 8),
              for (final w in [0.8, 0.6, 0.7]) ...[
                FractionallySizedBox(
                  widthFactor: w,
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(
                        color: p.surface2,
                        borderRadius: BorderRadius.circular(6)),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
            for (final e in _errors)
              NoteBox.text(e,
                  icon: LucideIcons.circleAlert,
                  tone: Tone.alert,
                  margin: const EdgeInsets.only(top: 8)),
            const SizedBox(height: 14),
            if (_done) ..._actions(context),
          ],
        ),
      ),
    );
  }

  Widget _stepRow(FlowPalette p, int k, bool isText) {
    final done = _step > k;
    final running = !_done && _step == k;
    final title = (k == 0 && isText) ? 'Nhận chữ chia sẻ' : _titles[k];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? p.base(Tone.group)
                  : (running ? p.soft(Tone.klass) : p.surface2),
            ),
            child: done
                ? Icon(LucideIcons.check, size: 16, color: p.onAccent)
                : running
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: p.strong(Tone.klass)))
                    : Icon(LucideIcons.ellipsis, size: 16, color: p.ink3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: done || running ? p.ink : p.ink3)),
                if (_details[k].isNotEmpty)
                  Text(_details[k],
                      style: TextStyle(fontSize: 12, color: p.ink2)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    if (_shiftSource != null) {
      return [
        NoteBox.text(
            'Đây là bảng ca. Chạm vào tên của bạn, app chỉ lấy đúng hàng đó.',
            icon: LucideIcons.pointer),
        const SizedBox(height: 10),
        ToneButton(
          label: 'Chọn hàng của tôi',
          icon: LucideIcons.rows3,
          expand: true,
          onPressed: () => Navigator.pop(
              context, _ReadingResult(shiftSourceId: _shiftSource)),
        ),
        if (_items > 0)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _ReadingResult(review: true)),
            child: Text('Duyệt $_items mục khác'),
          ),
      ];
    }
    if (_items == 0) {
      return [
        NoteBox.text(
          'Chưa đọc được mục nào${_typeLabel.isEmpty ? '' : ' ($_typeLabel)'}. Ảnh mờ thì thử chụp lại, hoặc gõ nhanh.',
          icon: LucideIcons.info,
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng')),
        ),
      ];
    }
    return [
      ToneButton(
        label: 'Duyệt $_items mục',
        icon: LucideIcons.inbox,
        expand: true,
        onPressed: () =>
            Navigator.pop(context, const _ReadingResult(review: true)),
      ),
      const SizedBox(height: 4),
      SizedBox(
        width: double.infinity,
        child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Để sau')),
      ),
    ];
  }
}
