import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../state/providers.dart';
import '../capture/quick_add_sheet.dart';

/// Việc và hạn nộp (C2 trong hồ sơ, màn 9).
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (data) {
        final now = DateTime.now();
        final open = data.tasks.where((t) => !t.done).toList();
        final done = data.tasks.where((t) => t.done).toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () => showQuickAddSheet(context, ref),
                icon: const Icon(LucideIcons.plus),
                label: const Text('Thêm việc'),
              ),
            ),
            const SizedBox(height: 8),
            if (open.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Không còn việc nào. Tốt lắm.')),
            for (final t in [...open, ...done])
              CheckboxListTile(
                value: t.done,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(t.title,
                    style: t.done ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
                subtitle: Text([
                  if (t.due != null) 'Hạn ${weekdayName(t.due!)} ${dm(t.due!)} ${hm(t.due!)}',
                  'ước lượng ${minutesText(t.estimateMin)}',
                ].join(' · ')),
                secondary: (!t.done && t.due != null && t.due!.isBefore(now))
                    ? const Icon(LucideIcons.circleAlert, color: FlowColors.alert)
                    : null,
                onChanged: (v) async {
                  final repo = await ref.read(repoProvider.future);
                  await repo.upsertTask(t.copyWith(done: v ?? false));
                  ref.invalidate(appDataProvider);
                },
              ),
          ],
        );
      },
    );
  }
}
