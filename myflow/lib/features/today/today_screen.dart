import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';
import '../capture/capture_actions.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../widgets/occurrence_tile.dart';

/// Màn Hôm nay (F1): lớp/ca kế tiếp, thay đổi, hạn gần, gợi ý, cảnh báo quá tải.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (data) {
        if (data.events.isEmpty && data.tasks.isEmpty) {
          return _EmptyToday(onShare: () => pickAndCapture(context, ref));
        }
        final now = DateTime.now();
        final today = dateOnly(now);
        final occ = data.occurrences(today, today.add(const Duration(days: 2)));
        final upcoming = occ.where((o) => o.end.isAfter(now)).toList();
        final next = upcoming.isEmpty ? null : upcoming.first;
        final changed = occ.where((o) => o.changed).toList();
        final soon = data.tasks
            .where((t) => !t.done && t.due != null && t.due!.isAfter(now) && t.due!.difference(now).inHours <= 72)
            .toList();
        final busy = data.occurrences(now, now.add(const Duration(days: 14))).map((o) => o.range).toList();
        final checks = Planner().edf(data.tasks, busy, now, k: data.kFactor);
        final overloaded = checks.where((c) => c.overloaded).toList();
        final meetings = upcoming.where((o) => o.event.kind == EventKind.meeting).toList();
        final theme = Theme.of(context);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${weekdayName(now)}, ${dm(now)}', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (next != null) OccurrenceTile(o: next, label: 'Tiếp theo'),
            for (final o in changed) OccurrenceTile(o: o, label: 'Có thay đổi'),
            Card(
              color: FlowColors.suggest.withValues(alpha: 0.10),
              child: ListTile(
                leading: const Icon(Icons.bolt, color: FlowColors.suggest),
                title: const Text('Bây giờ làm gì?'),
                subtitle: const Text('Việc vừa khoảng trống kế tiếp'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NowScreen())),
              ),
            ),
            if (overloaded.isNotEmpty)
              Card(
                color: FlowColors.alert.withValues(alpha: 0.08),
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded, color: FlowColors.alert),
                  title: Text('Thiếu ${minutesText(overloaded.first.deficitMin)} trước hạn'),
                  subtitle: Text(overloaded.first.task.title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlanScreen())),
                ),
              ),
            if (soon.isNotEmpty) _Label('Hạn trong 3 ngày'),
            for (final t in soon)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.flag_outlined, color: FlowColors.deadline),
                title: Text(t.title),
                subtitle: Text('${weekdayName(t.due!)} ${dm(t.due!)} · ${hm(t.due!)}'),
              ),
            if (meetings.isNotEmpty) _Label('Hẹn nhóm'),
            for (final o in meetings) OccurrenceTile(o: o),
          ],
        );
      },
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.onShare});
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Lịch đang trống. Chia sẻ ảnh thời khoá biểu hoặc bảng ca để bắt đầu.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onShare,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Chọn ảnh thời khoá biểu'),
              ),
            ],
          ),
        ),
      );
}
