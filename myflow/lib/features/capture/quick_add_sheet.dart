import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/period_table.dart';
import '../../domain/quick_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../change/change_screen.dart';
import '../groups/groups_screen.dart';
import '../review/review_screen.dart';
import '../widgets/ui.dart';
import 'capture_actions.dart';

const _examples = [
  'thứ 6 này 23h59 nộp tiểu luận',
  'mai 7h tối họp nhóm ở thư viện',
  'CN tuần sau tiết 1-3 học bù KTL'
];

Tone _toneOf(QuickKind k) => switch (k) {
      QuickKind.task || QuickKind.exam => Tone.deadline,
      QuickKind.meeting => Tone.group,
      QuickKind.klass => Tone.klass,
      QuickKind.event => Tone.suggest,
    };

IconData _iconOf(QuickKind k) => switch (k) {
      QuickKind.task => LucideIcons.circleCheck,
      QuickKind.exam => LucideIcons.squarePen,
      QuickKind.meeting => LucideIcons.users,
      QuickKind.klass => LucideIcons.graduationCap,
      QuickKind.event => LucideIcons.calendarClock,
    };

/// Thêm nhanh (A5) kiểu TickTick: gõ như nhắn tin, app hiểu ngày giờ tiếng Việt ngay khi gõ.
/// Chắc chắn (có ngày, tin cậy cao, không trùng lịch) thì ghi thẳng, kèm Hoàn tác; chưa chắc thì đưa vào hộp duyệt.
/// Hàng nút dưới mở các cửa vào khác: chụp ảnh, chọn ảnh, dán tin đổi lịch, quét mã.
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref, {String? initial}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final result = await showModalBottomSheet<_QuickResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (ctx) => _QuickAdd(periods: data.periods, initial: initial),
  );
  if (result == null || !context.mounted) return;
  switch (result.action) {
    case _QuickAction.camera:
      await takePhotoAndCapture(context, ref);
      return;
    case _QuickAction.gallery:
      await pickAndCapture(context, ref);
      return;
    case _QuickAction.paste:
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      navigator.push(MaterialPageRoute(builder: (_) => ChangeScreen(initialText: clip?.text)));
      return;
    case _QuickAction.scan:
      if (context.mounted) await scanAndHandle(context, ref);
      return;
    case _QuickAction.save:
      break;
  }
  final capture = ref.read(captureProvider);
  final x = await capture.fromQuick(result.text, at: result.at, priority: result.priority);
  if (x == null) return;
  final sure = x.confidence >= 0.8 && x.payload['ask'] == null && x.payload['warn'] == null;
  if (sure && await capture.apply(x) == null) {
    final what = x.kind == 'task' ? 'Việc' : 'Lịch';
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      content: Text('Đã thêm vào $what: ${x.payload['title'] ?? ''}'),
      action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () async {
          if (await capture.undo(x.id)) await capture.reject(x);
        },
      ),
    ));
    return;
  }
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(x.payload['warn'] != null
        ? 'Có thể trùng lịch, đã đưa vào hộp duyệt để bạn xem lại'
        : 'App chưa chắc ngày giờ, đã đưa vào hộp duyệt'),
    action: SnackBarAction(
      label: 'Duyệt',
      onPressed: () => navigator.push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
    ),
  ));
}

enum _QuickAction { save, camera, gallery, paste, scan }

class _QuickResult {
  const _QuickResult(this.action, {this.text = '', this.at, this.priority});
  final _QuickAction action;
  final String text;
  final DateTime? at;
  final int? priority;
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd({required this.periods, this.initial});
  final PeriodTable periods;
  final String? initial;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  late final TextEditingController _text = TextEditingController(text: widget.initial ?? '');
  late final QuickParser _parser = QuickParser(VnDateTimeParser(periods: widget.periods));
  final DateTime _anchor = DateTime.now();
  DateTime? _at;
  int? _priority;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _at ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      helpText: 'Chọn ngày',
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at ?? DateTime(2000, 1, 1, 23, 59)),
      helpText: 'Chọn giờ',
    );
    setState(() => _at = DateTime(d.year, d.month, d.day, t?.hour ?? 23, t?.minute ?? 59));
  }

  void _close(_QuickAction a) => Navigator.pop(context, _QuickResult(a));

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final txt = _text.text.trim();
    final r = txt.isEmpty ? null : _parser.parse(txt, _anchor);
    final s = _at ?? r?.start;
    final isTask = r == null || r.isTask;
    final flag = _priority == null ? p.ink3 : TaskCheck.colorFor(context, _priority!);
    String whenText() {
      if (s == null) return 'Chưa có ngày';
      final hasTime = _at != null || (r?.hasTime ?? false);
      final day = dayLabel(s, _anchor);
      if (!hasTime) return isTask ? '$day · 23:59' : day;
      final end = _at == null ? r?.end : null;
      return '$day · ${hm(s)}${end != null ? '–${hm(end)}' : ''}';
    }

    Widget tool(IconData icon, String tip, VoidCallback onTap, {Color? color}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, size: 22, color: color ?? p.ink2),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 10, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.ink),
                decoration: InputDecoration(
                  hintText: 'Thêm việc hoặc lịch…',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.only(right: 8, bottom: 6),
                  hintStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.ink3),
                ),
              ),
              if (r == null)
                SizedBox(
                  height: 36,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final e in _examples)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(e),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() {
                            _text.text = e;
                            _text.selection = TextSelection.collapsed(offset: e.length);
                          }),
                        ),
                      ),
                  ]),
                )
              else
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  ToneChip(quickKindLabel(r.kind), icon: _iconOf(r.kind), tone: _toneOf(r.kind)),
                  ToneChip(whenText(), icon: LucideIcons.calendarDays, tone: s == null ? Tone.neutral : Tone.klass),
                  if (r.location != null) ToneChip(r.location!, icon: LucideIcons.mapPin),
                  if (r.title.isNotEmpty && r.title != txt)
                    Text('“${r.title}”', style: TextStyle(fontSize: 13, color: p.ink2, fontStyle: FontStyle.italic)),
                ]),
              const SizedBox(height: 6),
              Row(children: [
                tool(LucideIcons.calendarDays, 'Chọn ngày giờ', _pickDate,
                    color: _at != null ? p.strong(Tone.klass) : null),
                tool(
                    LucideIcons.flag,
                    'Mức ưu tiên',
                    () => setState(() => _priority = switch (_priority) {
                          null => 3,
                          3 => 2,
                          2 => 1,
                          _ => null,
                        }),
                    color: flag),
                Container(width: 1, height: 22, color: p.line, margin: const EdgeInsets.symmetric(horizontal: 4)),
                tool(LucideIcons.camera, 'Chụp ảnh', () => _close(_QuickAction.camera)),
                tool(LucideIcons.image, 'Chọn ảnh', () => _close(_QuickAction.gallery)),
                tool(LucideIcons.clipboardPaste, 'Dán tin đổi lịch', () => _close(_QuickAction.paste)),
                tool(LucideIcons.scanLine, 'Quét mã nhóm', () => _close(_QuickAction.scan)),
                const Spacer(),
                Semantics(
                  button: true,
                  label: 'Thêm',
                  child: Material(
                    color: txt.isEmpty ? p.surface3 : p.base(Tone.klass),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: txt.isEmpty
                          ? null
                          : () => Navigator.pop(
                              context, _QuickResult(_QuickAction.save, text: txt, at: _at, priority: _priority)),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(LucideIcons.arrowUp, color: txt.isEmpty ? p.ink3 : p.onAccent),
                      ),
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
