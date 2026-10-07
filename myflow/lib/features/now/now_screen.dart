import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';

/// Bây giờ làm gì? (E1) và hiệu chỉnh ước lượng theo thời gian làm thật (E2 / mục 17H).
class NowScreen extends ConsumerStatefulWidget {
  const NowScreen({super.key});

  @override
  ConsumerState<NowScreen> createState() => _NowScreenState();
}

class _NowScreenState extends ConsumerState<NowScreen> {
  String? _runningId;
  DateTime? _startedAt;

  Future<void> _finish(TaskItem t, double k) async {
    final started = _startedAt;
    if (started == null) return;
    final actual = DateTime.now().difference(started).inMinutes;
    final repo = await ref.read(repoProvider.future);
    await repo.upsertTask(t.copyWith(done: true, actualMin: actual));
    await repo.setSetting('k', Planner.updateK(k, actual < 1 ? 1 : actual, t.estimateMin).toStringAsFixed(3));
    setState(() {
      _runningId = null;
      _startedAt = null;
    });
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Bây giờ làm gì?')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          final now = DateTime.now();
          final busy = data.occurrences(now, now.add(const Duration(days: 2))).map((o) => o.range).toList();
          final planner = Planner();
          final slots = planner.freeSlots(busy, now, now.add(const Duration(days: 2)));
          if (slots.isEmpty) {
            return const Center(child: Text('Hôm nay không còn khoảng trống trong giờ thức.'));
          }
          final slot = slots.first;
          final ranked = planner.nowWhat(data.tasks, slot, now, k: data.kFactor);
          final theme = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Khoảng trống kế tiếp', style: theme.textTheme.titleSmall),
              Text('${weekdayName(slot.start)} ${hm(slot.start)}–${hm(slot.end)} · ${minutesText(slot.duration.inMinutes)}',
                  style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              if (ranked.isEmpty) const Text('Không có việc nào đang mở.'),
              for (final r in ranked)
                Card(
                  color: r == ranked.first ? FlowColors.suggest.withValues(alpha: 0.10) : null,
                  child: ListTile(
                    title: Text(r.task.title),
                    subtitle: Text([
                      'cần khoảng ${minutesText((r.task.estimateMin * data.kFactor).round())}',
                      if (!r.fits) 'làm một phần',
                      if (r.task.due != null) 'hạn ${dm(r.task.due!)} ${hm(r.task.due!)}',
                    ].join(' · ')),
                    trailing: _runningId == r.task.id
                        ? FilledButton(onPressed: () => _finish(r.task, data.kFactor), child: const Text('Xong'))
                        : OutlinedButton(
                            onPressed: _runningId != null
                                ? null
                                : () => setState(() {
                                      _runningId = r.task.id;
                                      _startedAt = DateTime.now();
                                    }),
                            child: const Text('Bắt đầu'),
                          ),
                  ),
                ),
              const SizedBox(height: 12),
              Text('Hệ số ước lượng của bạn: ${data.kFactor.toStringAsFixed(2)} (học từ thời gian làm thật).',
                  style: theme.textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}
