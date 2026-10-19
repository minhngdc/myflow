import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../now/now_screen.dart';
import '../projects/project_detail_screen.dart';
import 'ui.dart';

/// Thời lượng ước tính đã chỉnh theo thói quen riêng (hệ số k), làm tròn 5 phút.
String estimateText(int estimateMin, double k) {
  final m = ((estimateMin * k) / 5).round() * 5;
  return minutesText(m < 5 ? 5 : m);
}

/// Đánh dấu xong / bỏ xong, có Hoàn tác.
Future<void> toggleTaskDone(BuildContext context, WidgetRef ref, TaskItem t) async {
  final repo = await ref.read(repoProvider.future);
  await repo.upsertTask(t.copyWith(done: !t.done));
  ref.invalidate(appDataProvider);
  if (!t.done && context.mounted) {
    showFlowSnack(context, 'Đã xong “${t.title}”', action: 'Hoàn tác', onAction: () async {
      await repo.upsertTask(t.copyWith(done: false));
      ref.invalidate(appDataProvider);
    });
  }
}

Future<void> deleteTask(BuildContext context, WidgetRef ref, TaskItem t) async {
  final repo = await ref.read(repoProvider.future);
  await repo.deleteTask(t.id);
  ref.invalidate(appDataProvider);
  if (context.mounted) {
    showFlowSnack(context, 'Đã xoá “${t.title}”', action: 'Hoàn tác', onAction: () async {
      await repo.upsertTask(t);
      ref.invalidate(appDataProvider);
    });
  }
}

/// Dòng việc kiểu TickTick: ô tick tròn theo mức ưu tiên, tên, dòng phụ, hạn bên phải (đỏ khi quá hạn).
/// Vuốt phải để xong, vuốt trái để xoá. Chạm để mở chi tiết.
class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.t, required this.data, required this.now, this.swipe = true});
  final TaskItem t;
  final AppData data;
  final DateTime now;
  final bool swipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final due = t.due;
    final overdue = !t.done && due != null && due.isBefore(now);
    final today = due != null && sameDay(due, now);
    final project = t.projectId == null ? null : data.project(t.projectId!);
    final meta = <String>[
      if (project != null) project.title,
      if (!t.isMine) 'Giao cho ${t.assignee}',
      'Khoảng ${estimateText(t.estimateMin, data.kFactor)}',
    ];
    final dueColor = t.done ? p.ink3 : (overdue ? p.strong(Tone.alert) : (today ? p.strong(Tone.klass) : p.ink3));
    final row = InkWell(
      onTap: () => project != null
          ? pushScreen(context, ProjectDetailScreen(projectId: project.id))
          : showTaskDetail(context, ref, t),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 14, 6),
        child: Row(children: [
          TaskCheck(done: t.done, priority: t.priority, onTap: () => toggleTaskDone(context, ref, t)),
          const SizedBox(width: 4),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: t.done ? p.ink3 : p.ink,
                    decoration: t.done ? TextDecoration.lineThrough : null,
                    decorationColor: p.ink3,
                  )),
              const SizedBox(height: 2),
              Row(children: [
                if (project != null) ...[
                  Icon(LucideIcons.folderKanban, size: 13, color: p.ink3),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(meta.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: flowBodyFont, fontSize: 12.5, color: p.ink3)),
                ),
              ]),
            ]),
          ),
          if (due != null) ...[
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(overdue && !today ? dueShort(due, now) : dueShort(due, now),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: dueColor)),
              Text(hm(due), style: TextStyle(fontSize: 12, color: overdue ? dueColor : p.ink3)),
            ]),
          ],
        ]),
      ),
    );
    if (!swipe) return row;
    return Dismissible(
      key: ValueKey('task-${t.id}-${t.done}'),
      background:
          _swipeBg(context, LucideIcons.check, t.done ? 'Chưa xong' : 'Xong', p.base(Tone.group), Alignment.centerLeft),
      secondaryBackground: _swipeBg(context, LucideIcons.trash2, 'Xoá', p.base(Tone.alert), Alignment.centerRight),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await toggleTaskDone(context, ref, t);
        } else {
          await deleteTask(context, ref, t);
        }
        return false;
      },
      child: row,
    );
  }

  Widget _swipeBg(BuildContext context, IconData icon, String label, Color color, Alignment align) => Container(
        color: color,
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Chi tiết một việc: sửa tên, hạn, mức ưu tiên, thời lượng; bắt đầu làm; xoá.
Future<void> showTaskDetail(BuildContext context, WidgetRef ref, TaskItem t) async {
  final title = TextEditingController(text: t.title);
  var due = t.due;
  var prio = t.priority;
  var est = t.estimateMin;
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      final p = ctx.flow;
      Widget prioChip(int v, String label) => ChoiceChip(
            selected: prio == v,
            onSelected: (_) => setState(() => prio = v),
            avatar: Icon(LucideIcons.flag, size: 16, color: TaskCheck.colorFor(ctx, v)),
            label: Text(label),
          );
      return Padding(
        padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: title,
              maxLines: 3,
              minLines: 1,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Tên việc',
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: 8),
            ListGroup(children: [
              ListRow(
                dense: true,
                lead: const LeadIcon(LucideIcons.calendarDays, tone: Tone.klass, size: 34),
                title: due == null ? 'Chưa có hạn' : '${dayLabel(due!, DateTime.now())} · ${hm(due!)}',
                subtitle: due == null ? 'Chạm để chọn ngày giờ' : dmy(due!),
                trailing: due == null
                    ? null
                    : IconButton(
                        tooltip: 'Bỏ hạn',
                        icon: Icon(LucideIcons.x, size: 18, color: p.ink3),
                        onPressed: () => setState(() => due = null),
                      ),
                onTap: () async {
                  final d = await showDatePicker(
                      context: ctx,
                      initialDate: due ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100));
                  if (d == null || !ctx.mounted) return;
                  final tm = await showTimePicker(
                      context: ctx, initialTime: TimeOfDay.fromDateTime(due ?? DateTime(2000, 1, 1, 23, 59)));
                  setState(() => due = DateTime(d.year, d.month, d.day, tm?.hour ?? 23, tm?.minute ?? 59));
                },
              ),
            ]),
            const SizedBox(height: 14),
            Text('Mức ưu tiên', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.ink2)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [prioChip(3, 'Cao'), prioChip(2, 'Vừa'), prioChip(1, 'Thấp')]),
            const SizedBox(height: 14),
            Text('Cần khoảng', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.ink2)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in const [15, 30, 60, 90, 120, 180, 240])
                ChoiceChip(selected: est == m, onSelected: (_) => setState(() => est = m), label: Text(minutesText(m))),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              IconButton(
                tooltip: 'Xoá việc',
                onPressed: () => Navigator.pop(ctx, 'delete'),
                icon: Icon(LucideIcons.trash2, color: p.strong(Tone.alert)),
              ),
              const Spacer(),
              if (!t.done)
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'start'),
                  icon: const Icon(LucideIcons.play, size: 18),
                  label: const Text('Bắt đầu'),
                ),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Lưu')),
            ]),
          ]),
        ),
      );
    }),
  );
  if (result == null || !context.mounted) return;
  if (result == 'delete') {
    await deleteTask(context, ref, t);
    return;
  }
  final repo = await ref.read(repoProvider.future);
  final updated = TaskItem(
    id: t.id,
    title: title.text.trim().isEmpty ? t.title : title.text.trim(),
    due: due,
    estimateMin: est,
    priority: prio,
    done: t.done,
    sourceId: t.sourceId,
    actualMin: t.actualMin,
    teamId: t.teamId,
    projectId: t.projectId,
    assignee: t.assignee,
    offsetDays: t.offsetDays,
  );
  await repo.upsertTask(updated);
  ref.invalidate(appDataProvider);
  if (result == 'start' && context.mounted) pushScreen(context, NowScreen(startTaskId: t.id));
}
