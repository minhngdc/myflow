import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../tasks/task_editor_screen.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'event_actions.dart';
import 'event_editor_screen.dart';

/// Menu "+ Tạo" (V15 mục 2): Sự kiện hoặc Việc là hai kiểu dữ liệu; Nói nhanh và Chụp/Ảnh chỉ là cách nhập,
/// luôn qua bước xem lại trước khi ghi.
Future<void> showCreateMenu(BuildContext context, WidgetRef ref, {DateTime? day}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      void then(void Function() action) {
        Navigator.pop(ctx);
        action();
      }

      final base = _defaultStart(day);
      final p = ctx.flow;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
              child: Text('Tạo mới', style: ctx.text.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text('Ảnh và giọng nói luôn vào bước xem lại, không tự ghi.',
                  style: TextStyle(fontFamily: flowBodyFont, fontSize: 13, color: p.ink2)),
            ),
            Row(children: [
              Expanded(
                child: _CreateTile(
                  index: 0,
                  icon: 'calendar',
                  tone: Tone.klass,
                  title: 'Sự kiện',
                  sub: 'Họp, hẹn, lịch học, chuyến đi',
                  onTap: () => then(() => showQuickCreate(context, ref, start: base)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CreateTile(
                  index: 1,
                  icon: 'tasks',
                  tone: Tone.group,
                  title: 'Việc cần làm',
                  sub: 'Hạn tuỳ chọn, hiện ở tab Việc',
                  onTap: () => then(() => showQuickCreate(context, ref, start: base, task: true)),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _CreateTile(
                  index: 2,
                  icon: 'voice',
                  tone: Tone.event,
                  title: 'Nói nhanh',
                  sub: 'Nói một câu → xem lại → lưu',
                  onTap: () => then(() => showQuickAddSheet(context, ref, voice: true)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CreateTile(
                  index: 3,
                  icon: 'ocr',
                  tone: Tone.suggest,
                  title: 'Chụp hoặc chọn ảnh',
                  sub: 'Ảnh lịch, vé, tin nhắn → duyệt',
                  onTap: () => then(() => showCaptureSheet(context, ref)),
                ),
              ),
            ]),
          ]),
        ),
      );
    },
  );
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({
    required this.index,
    required this.icon,
    required this.tone,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final int index;
  final String icon;
  final Tone tone;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return FadeSlideIn(
      index: index,
      offset: 22,
      child: Material(
        color: p.soft(tone),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KitIcon(icon, size: 44),
              const SizedBox(height: 10),
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 2),
              Text(sub,
                  maxLines: 2,
                  style: TextStyle(fontFamily: flowBodyFont, fontSize: 12.5, height: 1.3, color: p.strong(tone))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Giờ mặc định: mốc 30 phút kế tiếp của hôm nay, hoặc 9:00 của ngày khác.
DateTime _defaultStart(DateTime? day) {
  final now = DateTime.now();
  if (day != null && !sameDay(day, now)) return DateTime(day.year, day.month, day.day, 9);
  return nextHalfHour(now);
}

/// Hộp tạo nhanh tại ngày/giờ đã chọn (V15 mục 4.1: chạm ô trống mặc định 60 phút, kéo chọn thì theo khoảng đã
/// kéo; "Thêm tùy chọn" mở biểu mẫu đủ trường). Với Việc, hạn là tuỳ chọn.
Future<void> showQuickCreate(BuildContext context, WidgetRef ref,
    {required DateTime start, DateTime? end, bool task = false, String? title}) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _QuickCreateSheet(
      parentContext: context,
      ref: ref,
      start: start,
      end: end ?? start.add(const Duration(hours: 1)),
      task: task,
      title: title,
    ),
  );
}

class _QuickCreateSheet extends StatefulWidget {
  const _QuickCreateSheet({
    required this.parentContext,
    required this.ref,
    required this.start,
    required this.end,
    required this.task,
    this.title,
  });
  final BuildContext parentContext;
  final WidgetRef ref;
  final DateTime start;
  final DateTime end;
  final bool task;
  final String? title;

  @override
  State<_QuickCreateSheet> createState() => _QuickCreateSheetState();
}

class _QuickCreateSheetState extends State<_QuickCreateSheet> {
  late final _title = TextEditingController(text: widget.title ?? '');
  final _place = TextEditingController();
  late bool _task = widget.task;
  late DateTime _day = dateOnly(widget.start);
  late TimeOfDay _from = TimeOfDay.fromDateTime(widget.start);
  late TimeOfDay _to = TimeOfDay.fromDateTime(widget.end);

  /// Việc chưa đặt hạn.
  bool _noDue = false;
  bool _countdown = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    super.dispose();
  }

  DateTime _at(TimeOfDay t) => DateTime(_day.year, _day.month, _day.day, t.hour, t.minute);

  /// Kết thúc lúc 0:00 nghĩa là nửa đêm cuối ngày.
  DateTime get _endAt {
    final e = _at(_to);
    return (_to.hour == 0 && _to.minute == 0) ? e.add(const Duration(days: 1)) : e;
  }

  CalEvent _event() => CalEvent(
        id: newId(),
        kind: EventKind.event,
        title: _title.text.trim(),
        location: _place.text.trim().isEmpty ? null : _place.text.trim(),
        start: _at(_from),
        end: _endAt,
        pinned: _countdown,
      );

  /// Việc: hạn là giờ bắt đầu đã chọn (chạm ô 9:00 thì hạn 9:00).
  TaskItem _taskItem() => TaskItem(
        id: newId(),
        title: _title.text.trim(),
        due: _noDue ? null : _at(_from),
        createdAt: DateTime.now(),
      );

  String? _validate() {
    if (_title.text.trim().isEmpty) return 'Hãy nhập tên trước khi lưu.';
    if (!_task && !_endAt.isAfter(_at(_from))) return 'Giờ kết thúc cần sau giờ bắt đầu.';
    return null;
  }

  Future<void> _save() async {
    final err = _validate();
    if (err != null) {
      HapticFeedback.heavyImpact();
      setState(() => _error = err);
      return;
    }
    final messenger = ScaffoldMessenger.of(widget.parentContext);
    Navigator.pop(context);
    if (_task) {
      await saveTask(widget.ref, messenger, _taskItem());
    } else {
      await createEvent(widget.ref, messenger, _event());
    }
  }

  /// "Thêm tùy chọn": sang biểu mẫu đầy đủ, giữ nguyên dữ liệu đã nhập.
  void _more() {
    final ctx = widget.parentContext;
    Navigator.pop(context);
    if (_task) {
      pushScreen(ctx, TaskEditorScreen(draft: _taskItem()));
    } else {
      pushScreen(ctx, EventEditorScreen(draft: _event()));
    }
  }

  Future<void> _pickDay() async {
    final d =
        await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d != null) setState(() => _day = d);
  }

  Future<void> _pickTime(bool from) async {
    final t = await showTimePicker(context: context, initialTime: from ? _from : _to);
    if (t == null) return;
    setState(() {
      if (from) {
        final len = _at(_to).difference(_at(_from));
        _from = t;
        if (!_task && !len.isNegative) _to = TimeOfDay.fromDateTime(_at(t).add(len));
      } else {
        _to = t;
      }
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget chip(IconData icon, String label, VoidCallback onTap, {bool on = false}) => Material(
          color: on ? p.soft(Tone.klass) : p.surface2,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 17, color: on ? p.strong(Tone.klass) : p.ink2),
                const SizedBox(width: 8),
                Text(label,
                    style: TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? p.strong(Tone.klass) : p.ink)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 110,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: p.ink),
              decoration: InputDecoration(
                hintText: _task ? 'Tên việc cần làm' : 'Thêm tiêu đề',
                counterText: '',
                filled: false,
                border: UnderlineInputBorder(borderSide: BorderSide(color: p.line)),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.line)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.base(Tone.klass), width: 2)),
              ),
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            FlowSegmented<bool>(
              values: const [false, true],
              labels: const ['Sự kiện', 'Việc'],
              selected: _task,
              onChanged: (v) => setState(() {
                _task = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 12),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (!(_task && _noDue)) ...[
                  chip(LucideIcons.calendarDays, '${weekdayName(_day)}, ${dmy(_day)}', _pickDay),
                  if (_task)
                    chip(LucideIcons.hourglass, 'Hạn ${hm(_at(_from))}', () => _pickTime(true))
                  else ...[
                    chip(LucideIcons.clock, 'Bắt đầu ${hm(_at(_from))}', () => _pickTime(true)),
                    chip(LucideIcons.clockArrowDown, 'Kết thúc ${hm(_endAt)}', () => _pickTime(false)),
                  ],
                ],
                if (_task)
                  chip(_noDue ? LucideIcons.check : LucideIcons.inbox, 'Không đặt hạn',
                      () => setState(() => _noDue = !_noDue),
                      on: _noDue),
              ]),
            ),
            if (!_task) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _place,
                decoration: const InputDecoration(
                    prefixIcon: Icon(LucideIcons.mapPin, size: 18), hintText: 'Địa điểm hoặc link (tuỳ chọn)'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _countdown,
                onChanged: (v) => setState(() => _countdown = v ?? false),
                title: const Text('Đếm ngược cho dịp đặc biệt', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
                child: Muted(
                    _noDue
                        ? 'Việc sẽ nằm trong mục “Chưa có hạn” ở tab Việc.'
                        : 'Việc có hạn hiện thành mốc trên Lịch, không chiếm giờ bận.',
                    size: 12.5),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      key: ValueKey(_error),
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(children: [
                        Icon(LucideIcons.circleAlert, size: 16, color: p.strong(Tone.alert)),
                        const SizedBox(width: 6),
                        Expanded(
                            child: Text(_error!,
                                style: TextStyle(
                                    color: p.strong(Tone.alert), fontWeight: FontWeight.w700, fontSize: 13.5))),
                      ]),
                    ),
            ),
            Row(children: [
              TextButton(onPressed: _more, child: const Text('Thêm tùy chọn')),
              const Spacer(),
              FilledButton(onPressed: _save, child: const Text('Lưu')),
            ]),
          ]),
        ),
      ),
    );
  }
}
