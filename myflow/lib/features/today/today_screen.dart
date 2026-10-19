import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../services/device_calendar_service.dart';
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
          return _EmptyToday(
            profile: data.profile,
            onPickImage: () => pickAndCapture(context, ref),
            onEnableDeviceCalendar: () => _enableDeviceCalendar(context, ref),
          );
        }
        final now = DateTime.now();
        final today = dateOnly(now);
        final occ = data.occurrences(today, today.add(const Duration(days: 2)));
        final upcoming = occ.where((o) => o.end.isAfter(now)).toList();
        final next = upcoming.isEmpty ? null : upcoming.first;
        final changed = data
            .occurrences(today, addDays(today, 7))
            .where((o) => o.changed && o.end.isAfter(now))
            .toList();
        final showsShifts =
            data.profile == 'shift_worker' || data.profile == 'learner_worker';
        Occurrence? nextShift;
        if (showsShifts) {
          for (final o in data.occurrences(now, addDays(today, 14))) {
            if (o.event.kind == EventKind.shift && o.end.isAfter(now)) {
              nextShift = o;
              break;
            }
          }
        }
        final soon = data.tasks
            .where((t) =>
                !t.done &&
                t.due != null &&
                t.due!.isAfter(now) &&
                t.due!.difference(now).inHours <= 72)
            .toList();
        final busy = data
            .occurrences(now, now.add(const Duration(days: 14)))
            .map((o) => o.range)
            .toList();
        final checks = Planner().edf(data.tasks, busy, now, k: data.kFactor);
        final overloaded = checks.where((c) => c.overloaded).toList();
        final meetings =
            upcoming.where((o) => o.event.kind == EventKind.meeting).toList();
        final conflicts = ConflictDetector(
                campusByPrefix: data.campusPrefixes,
                travelMin: data.travelTimes)
            .find(upcoming)
            .toList();
        final theme = Theme.of(context);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${weekdayName(now)}, ${dm(now)}',
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (next != null) OccurrenceTile(o: next, label: 'Tiếp theo'),
            if (nextShift != null &&
                (next == null ||
                    nextShift.event.id != next.event.id ||
                    nextShift.start != next.start))
              OccurrenceTile(
                  o: nextShift,
                  label:
                      'Ca kế tiếp · ${weekdayName(nextShift.start)} ${dm(nextShift.start)}'),
            if (changed.isNotEmpty) const _Label('Thay đổi trong 7 ngày'),
            for (final o in changed)
              OccurrenceTile(
                  o: o,
                  label:
                      '${o.extra ? 'Học bù' : 'Đã đổi'} · ${weekdayName(o.start)} ${dm(o.start)}'),
            if (conflicts.isNotEmpty) const _Label('Trùng lịch'),
            for (final c in conflicts) _ConflictCard(c),
            Card(
              color: FlowColors.suggest.withValues(alpha: 0.10),
              child: ListTile(
                leading: const Icon(LucideIcons.zap, color: FlowColors.suggest),
                title: const Text('Bây giờ làm gì?'),
                subtitle: const Text('Việc vừa khoảng trống kế tiếp'),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const NowScreen())),
              ),
            ),
            if (overloaded.isNotEmpty)
              Card(
                color: FlowColors.alert.withValues(alpha: 0.08),
                child: ListTile(
                  leading: const Icon(LucideIcons.triangleAlert,
                      color: FlowColors.alert),
                  title: Text(
                      'Thiếu ${minutesText(overloaded.first.deficitMin)} trước hạn'),
                  subtitle: Text(overloaded.first.task.title),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const PlanScreen())),
                ),
              ),
            if (soon.isNotEmpty) const _Label('Hạn trong 3 ngày'),
            for (final t in soon)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    const Icon(LucideIcons.flag, color: FlowColors.deadline),
                title: Text(t.title),
                subtitle: Text(
                    '${weekdayName(t.due!)} ${dm(t.due!)} · ${hm(t.due!)}'),
              ),
            if (meetings.isNotEmpty) const _Label('Hẹn nhóm'),
            for (final o in meetings) OccurrenceTile(o: o),
          ],
        );
      },
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard(this.c);
  final Conflict c;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String detail;
    if (c.reason == 'travel') {
      final gap = c.b.start.difference(c.a.end).inMinutes;
      detail =
          'Cách nhau ${minutesText(gap)}, cần khoảng ${minutesText(c.needMin ?? 0)} để di chuyển.';
    } else {
      detail = 'Hai buổi trùng giờ.';
    }
    return Card(
      color: FlowColors.alert.withValues(alpha: 0.08),
      child: ListTile(
        leading:
            const Icon(LucideIcons.triangleAlert, color: FlowColors.alert),
        title: Text('${c.a.event.title} và ${c.b.event.title}'),
        subtitle: Text(
            '${weekdayName(c.a.start)} ${dm(c.a.start)} · ${hm(c.a.start)}–${hm(c.a.end)} / '
            '${hm(c.b.start)}–${hm(c.b.end)}\n$detail'),
        isThreeLine: true,
        textColor: theme.colorScheme.onSurface,
      ),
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

Future<void> _enableDeviceCalendar(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final svc = DeviceCalendarService();
  if (!await svc.ensurePermission()) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Cần quyền Lịch. Mở Cài đặt điện thoại để cho phép.')));
    return;
  }
  final ids = [
    for (final c in await svc.calendars())
      if (c.id != null) c.id!
  ];
  final repo = await ref.read(repoProvider.future);
  await repo.setSetting('device_calendars', ids.join(','));
  ref.invalidate(appDataProvider);
  messenger.showSnackBar(SnackBar(
      content: Text(ids.isEmpty
          ? 'Điện thoại chưa có lịch nào để đọc.'
          : 'Đang đọc ${ids.length} lịch trên điện thoại')));
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday(
      {required this.profile,
      required this.onPickImage,
      required this.onEnableDeviceCalendar});
  final String profile;
  final VoidCallback onPickImage;
  final VoidCallback onEnableDeviceCalendar;

  @override
  Widget build(BuildContext context) {
    if (profile == 'learner_worker') {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Chưa có lịch. Chọn ảnh thời khoá biểu hoặc bảng ca để bắt đầu.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onPickImage,
                icon: const Icon(LucideIcons.graduationCap),
                label: const Text('Chọn ảnh thời khoá biểu'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onPickImage,
                icon: const Icon(LucideIcons.briefcase),
                label: const Text('Chọn ảnh bảng ca'),
              ),
            ],
          ),
        ),
      );
    }

    final String message;
    final String label;
    final IconData icon;
    final VoidCallback action;
    switch (profile) {
      case 'shift_worker':
        message =
            'Chưa có ca nào. Chọn ảnh bảng ca để MyFlow xếp lịch cho bạn.';
        label = 'Chọn ảnh bảng ca';
        icon = LucideIcons.briefcase;
        action = onPickImage;
      case 'office':
        message =
            'Chưa có lịch. Bật đọc lịch điện thoại để MyFlow biết khi nào bạn bận.';
        label = 'Bật đọc lịch điện thoại';
        icon = LucideIcons.calendarCheck;
        action = onEnableDeviceCalendar;
      default:
        message = 'Lịch đang trống. Chọn ảnh thời khoá biểu để bắt đầu.';
        label = 'Chọn ảnh thời khoá biểu';
        icon = LucideIcons.imagePlus;
        action = onPickImage;
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
                onPressed: action, icon: Icon(icon), label: Text(label)),
          ],
        ),
      ),
    );
  }
}
