import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../calendar/event_actions.dart';
import '../widgets/ui.dart';
import 'task_editor_screen.dart';

/// "Hạn T6 16/10 · 18:00", "Quá hạn 2 ngày", "Hôm nay 17:00", "Chưa có hạn".
String taskDueLabel(TaskOcc o, DateTime now) {
  if (!o.dated) return o.done ? 'Đã xong' : 'Chưa có hạn';
  if (o.done) return 'Đã xong · hạn ${dm(o.due)}';
  if (o.due.isBefore(now)) {
    final d = dateOnly(now).difference(dateOnly(o.due)).inDays;
    return d == 0 ? 'Quá hạn · ${hm(o.due)} hôm nay' : 'Quá hạn $d ngày · ${dm(o.due)}';
  }
  if (sameDay(o.due, now)) return 'Hôm nay ${hm(o.due)}';
  if (sameDay(o.due, addDays(now, 1))) return 'Mai ${hm(o.due)}';
  return '${shortWeekday(o.due)} ${dm(o.due)} · ${hm(o.due)}';
}

/// Sắc thái của dòng hạn: quá hạn đỏ, hôm nay cam, đã xong xanh, còn lại trung tính.
Tone taskTone(TaskOcc o, DateTime now) {
  if (o.done) return Tone.group;
  if (o.overdue(now)) return Tone.alert;
  if (o.dated && sameDay(o.due, now)) return Tone.deadline;
  return Tone.neutral;
}

/// Một dòng việc (V15 mục 9: checkbox rõ, hoàn thành phản hồi nhẹ). Chạm vòng tròn là xong ngay, có Hoàn tác;
/// chạm dòng mở chi tiết. Nhãn việc khác hẳn sự kiện: vòng tròn, không có giờ bận.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({super.key, required this.occ, required this.now});
  final TaskOcc occ;
  final DateTime now;

  @override
  ConsumerState<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<TaskTile> {
  /// Hiện dấu xong ngay khi chạm, trước khi dữ liệu nạp lại.
  bool? _optimistic;

  @override
  void didUpdateWidget(TaskTile old) {
    super.didUpdateWidget(old);
    if (old.occ.done != widget.occ.done) _optimistic = null;
  }

  Future<void> _toggle() async {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _optimistic = !widget.occ.done);
    // Đợi vòng tròn vẽ xong dấu tích rồi mới ghi, để thấy phản hồi trước khi dòng rời danh sách.
    await Future<void>.delayed(const Duration(milliseconds: 260));
    await toggleTaskDone(ref, messenger, widget.occ);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final occ = widget.occ;
    final done = _optimistic ?? occ.done;
    final over = !done && occ.overdue(widget.now);
    final c = done ? p.base(Tone.group) : (over ? p.base(Tone.alert) : p.ink3);
    final tone = taskTone(occ, widget.now);
    return InkWell(
      onTap: () => pushScreen(context, TaskEditorScreen(task: occ.task, occ: occ)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
        child: Row(children: [
          Semantics(
            button: true,
            checked: done,
            label: done ? 'Đánh dấu chưa xong' : 'Đánh dấu đã xong',
            child: InkResponse(
              radius: 24,
              onTap: _toggle,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    width: done ? 24 : 22,
                    height: done ? 24 : 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? c : c.withValues(alpha: 0.06),
                      border: Border.all(color: c, width: 2),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                      child: done
                          ? Icon(LucideIcons.check, key: const ValueKey(true), size: 15, color: p.onAccent)
                          : const SizedBox(key: ValueKey(false)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 220),
                  style: TextStyle(
                    fontFamily: flowFont,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: done ? p.ink3 : p.ink,
                    decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
                    decorationColor: p.ink3,
                  ),
                  child: Text(occ.task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  _DuePill(text: taskDueLabel(occ, widget.now), tone: tone, undated: !occ.dated),
                  if (occ.task.repeat != Repeat.none) ...[
                    const SizedBox(width: 6),
                    Icon(LucideIcons.repeat, size: 13, color: p.ink3),
                  ],
                  if (occ.task.sourceId != null) ...[
                    const SizedBox(width: 6),
                    Icon(LucideIcons.image, size: 13, color: p.ink3),
                  ],
                  if ((occ.task.notes ?? '').isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Icon(LucideIcons.stickyNote, size: 13, color: p.ink3),
                  ],
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _DuePill extends StatelessWidget {
  const _DuePill({required this.text, required this.tone, required this.undated});
  final String text;
  final Tone tone;
  final bool undated;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final neutral = tone == Tone.neutral;
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: neutral ? p.surface2 : p.soft(tone),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(undated ? LucideIcons.inbox : LucideIcons.hourglass,
              size: 11.5, color: neutral ? p.ink2 : p.strong(tone)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: neutral ? p.ink2 : p.strong(tone))),
          ),
        ]),
      ),
    );
  }
}
