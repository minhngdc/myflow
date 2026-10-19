import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../capture/quick_add_sheet.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../projects/project_detail_screen.dart';
import '../widgets/ui.dart';

enum _Filter { mine, personal, team }

/// Việc và hạn nộp (màn 9): theo hạn, kèm ước lượng đã chỉnh theo thói quen riêng.
/// Quá hạn tô đỏ và kèm chữ, không chỉ dựa vào màu.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _Filter _filter = _Filter.mine;
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final now = DateTime.now();
        final k = data.kFactor;
        final all = switch (_filter) {
          _Filter.mine => data.myTasks,
          _Filter.personal => data.myTasks.where((t) => t.projectId == null && t.teamId == null).toList(),
          _Filter.team => data.tasks.where((t) => t.projectId != null || t.teamId != null).toList(),
        };
        final open = all.where((t) => !t.done).toList()
          ..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
        final done = all.where((t) => t.done).toList();
        final weekEnd = addDays(startOfWeek(now), 7);
        final overdue = open.where((t) => t.due != null && t.due!.isBefore(now)).toList();
        final thisWeek = open.where((t) => t.due != null && !t.due!.isBefore(now) && t.due!.isBefore(weekEnd)).toList();
        final later = open.where((t) => t.due == null || !t.due!.isBefore(weekEnd)).toList();
        final p = context.flow;

        Widget group(String title, List<TaskItem> list) => list.isEmpty
            ? const SizedBox.shrink()
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionHeader('$title · ${list.length}'),
                ListGroup(children: [for (final t in list) _TaskRow(t: t, k: k, data: data, now: now)]),
              ]);

        return FlowList(children: [
          FlowCard(
            tone: Tone.suggest,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LeadIcon(LucideIcons.gauge, tone: Tone.suggest, background: p.surface),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.ink, height: 1.45), children: [
                  TextSpan(
                      text: 'Hệ số ước lượng k = ${k.toStringAsFixed(2).replaceAll('.', ',')}. ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                    text: k > 1.05
                        ? 'Bạn thường làm lâu hơn dự kiến khoảng ${((k - 1) * 100).round()}%. App cộng phần này khi xếp lịch, và cập nhật mỗi lần bạn bấm Bắt đầu rồi Xong.'
                        : k < 0.95
                            ? 'Bạn thường làm nhanh hơn dự kiến. App bớt phần này khi xếp lịch.'
                            : 'Ước lượng của bạn khá sát. k học dần sau mỗi việc bấm Bắt đầu rồi Xong.',
                  ),
                ])),
              ),
            ]),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (f, l) in const [
                (_Filter.mine, 'Của bạn'),
                (_Filter.personal, 'Cá nhân'),
                (_Filter.team, 'Nhóm')
              ]) ...[
                PillButton(label: l, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                const SizedBox(width: 8),
              ],
              PillButton(label: 'Gõ nhanh', icon: LucideIcons.plus, onTap: () => showQuickAddSheet(context, ref)),
              const SizedBox(width: 8),
              PillButton(label: 'Thêm việc', icon: LucideIcons.listPlus, onTap: () => _addTask(context, data)),
            ]),
          ),
          if (open.isEmpty)
            EmptyState(
              icon: LucideIcons.circleCheck,
              title: 'Không còn việc nào',
              message: 'Chia sẻ ảnh đề bài, thông báo hạn nộp, hoặc gõ nhanh một câu.',
              actions: [
                ToneButton(
                    label: 'Gõ nhanh',
                    icon: LucideIcons.keyboard,
                    soft: true,
                    onPressed: () => showQuickAddSheet(context, ref)),
              ],
            ),
          group('Quá hạn', overdue),
          group('Tuần này', thisWeek),
          group('Sau', later),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => setState(() => _showDone = !_showDone),
              icon: Icon(_showDone ? LucideIcons.chevronUp : LucideIcons.chevronDown),
              label: Text('${_showDone ? 'Ẩn' : 'Hiện'} ${done.length} việc đã xong'),
            ),
            if (_showDone) ListGroup(children: [for (final t in done) _TaskRow(t: t, k: k, data: data, now: now)]),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: ToneButton(
                  label: 'Bây giờ làm gì?',
                  icon: LucideIcons.zap,
                  soft: true,
                  onPressed: () => pushScreen(context, const NowScreen())),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => pushScreen(context, const PlanScreen()),
                icon: const Icon(LucideIcons.chartColumn),
                label: const Text('Kế hoạch tuần'),
              ),
            ),
          ]),
        ]);
      },
    );
  }

  Future<void> _addTask(BuildContext context, AppData data) async {
    final title = TextEditingController();
    final est = TextEditingController(text: '60');
    DateTime? due;
    var prio = 2;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Thêm việc', style: ctx.text.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Việc gì?', hintText: 'Ví dụ: Bài tập KTL chương 5'),
              onChanged: (v) {
                final w = VnDateTimeParser(periods: data.periods).parse(v, DateTime.now());
                final s = w.start;
                if (s != null) setState(() => due = w.hasTime ? s : DateTime(s.year, s.month, s.day, 23, 59));
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(LucideIcons.calendarClock, size: 18),
              label: Text(due == null ? 'Chọn hạn' : 'Hạn ${weekdayName(due!)} ${dm(due!)} ${hm(due!)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: ctx,
                    initialDate: due ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100));
                if (d == null || !ctx.mounted) return;
                final t = await showTimePicker(context: ctx, initialTime: const TimeOfDay(hour: 23, minute: 59));
                setState(() => due = DateTime(d.year, d.month, d.day, t?.hour ?? 23, t?.minute ?? 59));
              },
            ),
            const SizedBox(height: 10),
            TextField(
                controller: est,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Ước lượng (phút)')),
            const SizedBox(height: 10),
            FlowSegmented<int>(
              values: const [1, 2, 3],
              labels: const ['Ưu tiên thấp', 'Vừa', 'Cao'],
              selected: prio,
              onChanged: (v) => setState(() => prio = v),
            ),
            const SizedBox(height: 14),
            ToneButton(label: 'Thêm', icon: LucideIcons.plus, expand: true, onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty) return;
    final repo = await ref.read(repoProvider.future);
    await repo.upsertTask(TaskItem(
      id: newId(),
      title: title.text.trim(),
      due: due,
      estimateMin: int.tryParse(est.text) ?? 60,
      priority: prio,
    ));
    ref.invalidate(appDataProvider);
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.t, required this.k, required this.data, required this.now});
  final TaskItem t;
  final double k;
  final AppData data;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final due = t.due;
    final overdue = !t.done && due != null && due.isBefore(now);
    final project = t.projectId == null ? null : data.project(t.projectId!);
    final chip = due == null
        ? const ToneChip('Không hạn')
        : overdue
            ? const ToneChip('Quá hạn', icon: LucideIcons.circleAlert, tone: Tone.alert)
            : ToneChip('${weekdayName(due).replaceFirst('Thứ ', 'T').replaceFirst('Chủ nhật', 'CN')} ${dm(due)}',
                tone: due.difference(now).inHours < 72 ? Tone.deadline : Tone.neutral);
    final est = t.estimateMin;
    final sub = <String>[
      if (project != null) project.title,
      if (!t.isMine) 'Phụ trách: ${t.assignee}',
      if (due != null) hm(due),
      '${minutesText(est)} → ${minutesText((est * k).round())}',
    ].join(' · ');
    return ListRow(
      lead: IconButton(
        tooltip: t.done ? 'Bỏ đánh dấu xong' : 'Đánh dấu xong',
        onPressed: () async {
          final repo = await ref.read(repoProvider.future);
          await repo.upsertTask(t.copyWith(done: !t.done));
          ref.invalidate(appDataProvider);
          if (!t.done && context.mounted) {
            showFlowSnack(context, 'Xong “${t.title}”. Bấm Bắt đầu ở Bây giờ làm gì để app học thời gian thật.',
                action: 'Hoàn tác', onAction: () async {
              await repo.upsertTask(t.copyWith(done: false));
              ref.invalidate(appDataProvider);
            });
          }
        },
        icon: Icon(t.done ? LucideIcons.circleCheck : LucideIcons.circle,
            color: t.done ? p.base(Tone.group) : p.ink3),
      ),
      title: t.title,
      strike: t.done,
      subtitle: sub,
      trailing: chip,
      onTap: project != null
          ? () => pushScreen(context, ProjectDetailScreen(projectId: project.id))
          : () => _edit(context, ref),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(t.title, style: ctx.text.titleMedium)),
          ListTile(
            leading: const Icon(LucideIcons.calendarPlus),
            title: const Text('Đổi hạn'),
            onTap: () => Navigator.pop(ctx, 'due'),
          ),
          ListTile(
            leading: const Icon(LucideIcons.trash2),
            title: const Text('Xoá việc'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (action == null || !context.mounted) return;
    final repo = await ref.read(repoProvider.future);
    if (!context.mounted) return;
    if (action == 'delete') {
      await repo.deleteTask(t.id);
      ref.invalidate(appDataProvider);
      if (context.mounted) {
        showFlowSnack(context, 'Đã xoá “${t.title}”', action: 'Hoàn tác', onAction: () async {
          await repo.upsertTask(t);
          ref.invalidate(appDataProvider);
        });
      }
      return;
    }
    final d = await showDatePicker(
        context: context, initialDate: t.due ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !context.mounted) return;
    final tm = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(t.due ?? DateTime(2000, 1, 1, 23, 59)));
    await repo.upsertTask(t.copyWith(due: DateTime(d.year, d.month, d.day, tm?.hour ?? 23, tm?.minute ?? 59)));
    ref.invalidate(appDataProvider);
  }
}
