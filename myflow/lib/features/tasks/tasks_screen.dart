import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../capture/quick_add_sheet.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../projects/projects_screen.dart';
import '../widgets/task_tile.dart';
import '../widgets/ui.dart';

enum _Filter { mine, personal, team }

/// Việc và hạn nộp (màn 9), bố cục kiểu TickTick: mục thu gọn theo hạn, ô tick tròn theo mức ưu tiên.
/// Quá hạn tô đỏ và luôn kèm chữ, không chỉ dựa vào màu.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _Filter _filter = _Filter.mine;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final p = context.flow;
        final now = DateTime.now();
        final today = dateOnly(now);
        final all = switch (_filter) {
          _Filter.mine => data.myTasks,
          _Filter.personal => data.myTasks.where((t) => t.projectId == null && t.teamId == null).toList(),
          _Filter.team => data.tasks.where((t) => t.projectId != null || t.teamId != null).toList(),
        };
        final open = all.where((t) => !t.done).toList()
          ..sort((a, b) {
            final c = (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999));
            return c != 0 ? c : b.priority.compareTo(a.priority);
          });
        final done = all.where((t) => t.done).toList()
          ..sort((a, b) => (b.due ?? DateTime(0)).compareTo(a.due ?? DateTime(0)));
        bool inDay(TaskItem t, int offset) => t.due != null && sameDay(t.due!, addDays(today, offset));
        final overdue = open.where((t) => t.due != null && t.due!.isBefore(now)).toList();
        final todayList = open.where((t) => inDay(t, 0) && !t.due!.isBefore(now)).toList();
        final tomorrow = open.where((t) => inDay(t, 1)).toList();
        final week = open
            .where((t) => t.due != null && !t.due!.isBefore(addDays(today, 2)) && t.due!.isBefore(addDays(today, 7)))
            .toList();
        final later = open.where((t) => t.due != null && !t.due!.isBefore(addDays(today, 7))).toList();
        final noDue = open.where((t) => t.due == null).toList();

        Widget section(String title, List<TaskItem> list, {Color? color, bool openInit = true}) => list.isEmpty
            ? const SizedBox.shrink()
            : CollapsibleSection(
                title: title,
                count: list.length,
                titleColor: color,
                initiallyOpen: openInit,
                children: [
                  ListGroup(inset: 48, children: [for (final t in list) TaskTile(t: t, data: data, now: now)]),
                ],
              );

        return FlowList(top: 0, children: [
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (f, l) in const [
                (_Filter.mine, 'Của tôi'),
                (_Filter.personal, 'Cá nhân'),
                (_Filter.team, 'Việc nhóm'),
              ]) ...[
                PillButton(label: l, selected: _filter == f, onTap: () => setState(() => _filter = f)),
                const SizedBox(width: 8),
              ],
              PillButton(
                  label: 'Dự án',
                  icon: LucideIcons.folderKanban,
                  onTap: () => pushScreen(context, const ProjectsScreen())),
            ]),
          ),
          const SizedBox(height: 10),
          Material(
            color: p.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.line)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => showQuickAddSheet(context, ref),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Row(children: [
                  Icon(LucideIcons.plus, color: p.strong(Tone.klass), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('Thêm việc, ví dụ “thứ 6 23h59 nộp tiểu luận”',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: flowBodyFont, fontSize: 14.5, color: p.ink3)),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (open.isEmpty)
            EmptyState(
              icon: LucideIcons.circleCheckBig,
              tone: Tone.group,
              title: done.isEmpty ? 'Chưa có việc nào' : 'Xong hết rồi!',
              message: 'Chia sẻ ảnh đề bài, thông báo hạn nộp, hoặc bấm + để gõ nhanh một câu.',
            ),
          section('Quá hạn', overdue, color: p.strong(Tone.alert)),
          section('Hôm nay', todayList),
          section('Ngày mai', tomorrow),
          section('7 ngày tới', week),
          section('Sau này', later),
          section('Không có hạn', noDue),
          section('Đã xong', done, color: p.ink3, openInit: false),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: _ToolCard(
                icon: LucideIcons.zap,
                tone: Tone.suggest,
                title: 'Bây giờ làm gì?',
                sub: 'Việc vừa khoảng trống',
                onTap: () => pushScreen(context, const NowScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ToolCard(
                icon: LucideIcons.chartColumn,
                tone: Tone.klass,
                title: 'Kế hoạch tuần',
                sub: 'Có kịp hạn không',
                onTap: () => pushScreen(context, const PlanScreen()),
              ),
            ),
          ]),
        ]);
      },
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard(
      {required this.icon, required this.tone, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final Tone tone;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FlowCard(
        margin: EdgeInsets.zero,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LeadIcon(icon, tone: tone, size: 36),
          const SizedBox(height: 10),
          Text(title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          Muted(sub, size: 12.5),
        ]),
      );
}
