import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../core/ids.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';

/// Kế hoạch tuần (E2): giờ cần so với giờ trống trước từng hạn, theo EDF.
/// Biểu đồ cột giờ cần / giờ trống, nút xếp khối học 25 phút theo EDF, và chia khối ôn tính lùi từ ngày thi.
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Kế hoạch tuần')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          final now = DateTime.now();
          // Khối học đã xếp không tính là giờ bận, để giờ trống không tự co lại sau mỗi lần xếp.
          final busy = _busy(data, now);
          final checks = Planner().edf(data.tasks, busy, now, k: data.kFactor);
          if (checks.isEmpty) {
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Chưa có việc nào có hạn.'),
              const SizedBox(height: 12),
              _ExamButton(onPressed: () => _pickExam(context, ref, data)),
            ]);
          }
          final over = checks.where((c) => c.overloaded).toList();
          final theme = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                over.isEmpty ? 'Tuần này ổn: mọi hạn đều đủ giờ trống.' : 'Có ${over.length} hạn không đủ giờ trống.',
                style: theme.textTheme.titleMedium?.copyWith(color: over.isEmpty ? FlowColors.group : FlowColors.alert),
              ),
              const SizedBox(height: 12),
              _NeedVsFreeChart(checks: checks),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => _arrange(context, ref, data),
                  icon: const Icon(LucideIcons.sparkles),
                  label: const Text('Xếp khối học'),
                ),
                _ExamButton(onPressed: () => _pickExam(context, ref, data)),
              ]),
              const SizedBox(height: 12),
              for (final c in checks)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.task.title, style: theme.textTheme.titleSmall),
                        Text('Hạn ${weekdayName(c.task.due!)} ${dm(c.task.due!)} ${hm(c.task.due!)}'),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: c.availableMin == 0 ? 1.0 : (c.requiredMin / c.availableMin).clamp(0.0, 1.0).toDouble(),
                          color: c.overloaded ? FlowColors.alert : FlowColors.group,
                        ),
                        const SizedBox(height: 4),
                        Text('Cần ${minutesText(c.requiredMin)} · trống ${minutesText(c.availableMin)}'
                            '${c.overloaded ? ' · thiếu ${minutesText(c.deficitMin)}' : ''}'),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  static const _prefix = 'study_';

  static List<TimeRange> _busy(AppData data, DateTime now) => data
      .occurrences(now, now.add(const Duration(days: 14)))
      .where((o) => !o.event.id.startsWith(_prefix))
      .map((o) => o.range)
      .toList();

  Future<void> _save(BuildContext context, WidgetRef ref, StudyPlan plan,
      AppData data) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = await ref.read(repoProvider.future);
    for (final e in data.events.where((e) => e.id.startsWith(_prefix))) {
      await repo.deleteEvent(e.id);
    }
    for (final b in plan.blocks) {
      await repo.insertEvent(CalEvent(
        id: '$_prefix${newId()}',
        kind: EventKind.event,
        title: 'Học: ${b.task.title}',
        start: b.range.start,
        end: b.range.end,
      ));
    }
    ref.invalidate(appDataProvider);
    final missing = plan.unplaced.values.fold<int>(0, (a, b) => a + b);
    messenger.showSnackBar(SnackBar(
        content: Text(missing == 0
            ? 'Đã xếp ${plan.blocks.length} khối học 25 phút.'
            : 'Đã xếp ${plan.blocks.length} khối, còn thiếu $missing khối vì không đủ giờ trống.')));
  }

  Future<void> _arrange(BuildContext context, WidgetRef ref, AppData data) async {
    final now = DateTime.now();
    final plan = Planner()
        .scheduleBlocks(data.tasks, _busy(data, now), now, k: data.kFactor);
    if (plan.blocks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không có chỗ trống để xếp khối học.')));
      return;
    }
    await _save(context, ref, plan, data);
  }

  Future<void> _pickExam(BuildContext context, WidgetRef ref, AppData data) async {
    final now = DateTime.now();
    final exams = data
        .occurrences(now, now.add(const Duration(days: 90)))
        .where((o) => o.event.kind == EventKind.exam && o.start.isAfter(now))
        .toList();
    if (exams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa có kỳ thi nào trong 90 ngày tới.')));
      return;
    }
    final picked = await showModalBottomSheet<Occurrence>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(title: Text('Chọn kỳ thi để chia khối ôn')),
          for (final o in exams)
            ListTile(
              title: Text(o.event.title),
              subtitle: Text('${weekdayName(o.start)} ${dm(o.start)} ${hm(o.start)}'),
              onTap: () => Navigator.pop(ctx, o),
            ),
        ]),
      ),
    );
    if (picked == null || !context.mounted) return;
    final plan = Planner().examBlocks(
      TaskItem(id: picked.event.id, title: picked.event.title, due: picked.start),
      picked.start,
      _busy(data, now),
      now,
    );
    if (plan.blocks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không còn ngày trống trước kỳ thi này.')));
      return;
    }
    await _save(context, ref, plan, data);
  }
}

class _ExamButton extends StatelessWidget {
  const _ExamButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(LucideIcons.graduationCap),
        label: const Text('Ôn thi'),
      );
}

/// Cột đôi cho từng hạn: giờ cần (đỏ nếu thiếu) cạnh giờ trống.
class _NeedVsFreeChart extends StatelessWidget {
  const _NeedVsFreeChart({required this.checks});
  final List<DeadlineCheck> checks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = checks.take(6).toList();
    double h(int min) => min / 60.0;
    final maxY = shown
        .map((c) => h(c.requiredMin > c.availableMin ? c.requiredMin : c.availableMin))
        .fold<double>(1, (a, b) => b > a ? b : a);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Giờ cần so với giờ trống (giờ)', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              height: 180,
              child: BarChart(BarChartData(
                maxY: maxY * 1.15,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) {
                        final d = shown[v.toInt()].task.due!;
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(dm(d), style: theme.textTheme.labelSmall),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < shown.length; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: h(shown[i].requiredMin),
                        width: 12,
                        color: shown[i].overloaded ? FlowColors.alert : FlowColors.suggest,
                      ),
                      BarChartRodData(
                        toY: h(shown[i].availableMin),
                        width: 12,
                        color: FlowColors.group,
                      ),
                    ]),
                ],
              )),
            ),
            const SizedBox(height: 4),
            Row(children: [
              _Dot(FlowColors.suggest), const Text(' Cần   '),
              _Dot(FlowColors.group), const Text(' Trống   '),
              _Dot(FlowColors.alert), const Text(' Thiếu giờ'),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
      width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}
