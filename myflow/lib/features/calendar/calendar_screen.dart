import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time_utils.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/occurrence_tile.dart';

/// Lịch tuần dạng danh sách. TODO(TV3): thay bằng table_calendar có chế độ ngày/tuần.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (data) {
        final monday = startOfWeek(DateTime.now());
        final weekStart = DateTime(monday.year, monday.month, monday.day + 7 * _offset);
        final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
        final occ = data.occurrences(weekStart, weekEnd);
        final conflicts = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes).find(occ);
        final flagged = <Occurrence>{for (final c in conflicts) ...[c.a, c.b]};
        final theme = Theme.of(context);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(onPressed: () => setState(() => _offset--), icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: Center(
                      child: Text('${dm(weekStart)} – ${dm(weekEnd.subtract(const Duration(days: 1)))}',
                          style: theme.textTheme.titleMedium),
                    ),
                  ),
                  IconButton(onPressed: () => setState(() => _offset++), icon: const Icon(Icons.chevron_right)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (var d = 0; d < 7; d++) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Text(
                        '${weekdayNames[d]} ${dm(DateTime(weekStart.year, weekStart.month, weekStart.day + d))}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    for (final o in occ.where((x) => sameDay(x.start, DateTime(weekStart.year, weekStart.month, weekStart.day + d))))
                      OccurrenceTile(o: o, conflict: flagged.contains(o), onTap: () => _details(context, o)),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _details(BuildContext context, Occurrence o) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(o.event.title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('${eventKindLabel(o.event.kind)} · ${weekdayName(o.start)} ${dm(o.start)} · ${hm(o.start)}–${hm(o.end)}'),
              if (o.location != null) Text('Phòng / địa điểm: ${o.location}'),
              if (o.event.weekly) const Text('Lặp hằng tuần'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  if (o.event.sourceId != null)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(context,
                            MaterialPageRoute(builder: (_) => SourceViewerScreen(sourceId: o.event.sourceId!)));
                      },
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Xem ảnh gốc'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final ok = await DeviceCalendarService()
                          .addToFirstWritable(o.event.title, o.start, o.end, location: o.location);
                      messenger.showSnackBar(SnackBar(
                          content: Text(ok ? 'Đã ghi vào lịch điện thoại' : 'Chưa ghi được. Kiểm tra quyền Lịch.')));
                    },
                    icon: const Icon(Icons.event_available_outlined),
                    label: const Text('Ghi vào lịch điện thoại'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
