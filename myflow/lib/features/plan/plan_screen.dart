import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';

/// Kế hoạch tuần (E2): giờ cần so với giờ trống trước từng hạn, theo EDF.
/// TODO(TV3): biểu đồ fl_chart và xếp khối học bài tự động (nên làm).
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
          final busy = data.occurrences(now, now.add(const Duration(days: 14))).map((o) => o.range).toList();
          final checks = Planner().edf(data.tasks, busy, now, k: data.kFactor);
          if (checks.isEmpty) return const Center(child: Text('Chưa có việc nào có hạn.'));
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
}
