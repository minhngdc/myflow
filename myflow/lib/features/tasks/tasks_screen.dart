import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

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
<<<<<<< Updated upstream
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
=======
        ),
      // ---- Bộ lọc ----
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final f in TaskFilter.values) ...[
              _FilterChip(
                label: _filterLabels[f]!,
                count: counts[f] ?? 0,
                selected: _filter == f,
                alert: f == TaskFilter.overdue && (counts[f] ?? 0) > 0,
                onTap: () => setState(() => _filter = f),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        child: KeyedSubtree(
          key: ValueKey(_filter),
          child: empty ? _empty(context) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: list),
        ),
      ),
      const SizedBox(height: 18),
      const NoteBox(
        icon: AppIcons.info,
        child: Text('Việc có hạn hiện thành mốc trên Lịch, không chiếm giờ bận. Muốn dành giờ để làm: mở việc → '
            '“Xếp thời gian làm”.'),
      ),
    ]);
  }

  Widget _empty(BuildContext context) {
    void add() => _focus.requestFocus();
    return switch (_filter) {
      TaskFilter.done => const EmptyState(
          icon: AppIcons.listChecks,
          sticker: Sticker.noData,
          title: 'Chưa có việc nào xong',
          message: 'Chạm vòng tròn bên trái một việc để đánh dấu xong.'),
      TaskFilter.overdue => const EmptyState(
          icon: AppIcons.circleCheckBig,
          sticker: Sticker.success,
          tone: Tone.group,
          title: 'Không có việc quá hạn',
          message: 'Mọi việc đều trong hạn. Cứ thong thả nhé.'),
      TaskFilter.undated => EmptyState(
          icon: AppIcons.inbox,
          sticker: Sticker.ready,
          title: 'Chưa có việc nào không hạn',
          message: 'Gõ tên việc vào ô phía trên rồi nhấn Thêm. Không cần chọn ngày.',
          actions: [OutlinedButton(onPressed: add, child: const Text('Thêm việc'))]),
      _ => EmptyState(
          icon: AppIcons.circleCheckBig,
          sticker: Sticker.taskDone,
          tone: Tone.group,
          title: _filter == TaskFilter.open ? 'Không còn việc nào đang chờ' : 'Không có việc nào ở đây',
          message: 'Gõ “nộp báo cáo thứ 6 14h” vào ô phía trên: MyFlow tự hiểu hạn.',
          actions: [OutlinedButton(onPressed: add, child: const Text('Thêm việc'))]),
    };
  }
}

/// Ô thêm việc nhanh: gõ tên (có thể kèm ngày giờ), Enter để lưu. Ngày giờ đọc được hiện thành chip, chạm × để bỏ.
class _QuickAddBar extends StatelessWidget {
  const _QuickAddBar({
    required this.controller,
    required this.focus,
    required this.due,
    required this.hasParsedDate,
    required this.onChanged,
    required this.onSubmit,
    required this.onClearDate,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final DateTime? due;
  final bool hasParsedDate;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onClearDate;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: p.cardShadow),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: p.cardBorder),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const SizedBox(width: 8),
              Icon(AppIcons.circlePlus, size: 22, color: p.base(Tone.klass)),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  maxLength: 110,
                  decoration: const InputDecoration(
                    hintText: 'Thêm việc… vd: nộp báo cáo thứ 6 14h',
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                  ),
                  onChanged: (_) => onChanged(),
                  onSubmitted: (_) => onSubmit(),
                ),
              ),
              ListenableBuilder(
                listenable: controller,
                builder: (_, __) => AnimatedScale(
                  scale: controller.text.trim().isEmpty ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: IconButton.filled(
                    tooltip: 'Thêm việc',
                    onPressed: onSubmit,
                    icon: const Icon(AppIcons.arrowUp, size: 20),
                  ),
                ),
              ),
            ]),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: due == null || !hasParsedDate
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 8, 8),
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
                          decoration:
                              BoxDecoration(color: p.soft(Tone.deadline), borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(AppIcons.hourglass, size: 13, color: p.strong(Tone.deadline)),
                            const SizedBox(width: 5),
                            Text(
                                'Hạn ${dayLabel(due!, now).toLowerCase()}'
                                '${due!.hour == 23 && due!.minute == 59 ? '' : ' · ${hm(due!)}'}',
                                style: TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w800, color: p.strong(Tone.deadline))),
                            InkResponse(
                              radius: 14,
                              onTap: onClearDate,
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(AppIcons.x, size: 13, color: p.strong(Tone.deadline)),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(child: Muted('Chạm × nếu đọc nhầm', size: 12)),
                      ]),
                    ),
>>>>>>> Stashed changes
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
