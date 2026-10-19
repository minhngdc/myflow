import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/occurrence_tile.dart';

enum _CalView { day, week }

/// Lịch tuần/ngày bằng table_calendar: chấm màu theo loại, ngày xung đột viền đỏ, bấm ngày hiện danh sách.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _focused = dateOnly(DateTime.now());
  DateTime _selected = dateOnly(DateTime.now());
  _CalView _view = _CalView.day;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (data) {
        final weekStart = startOfWeek(_focused);
        final weekEnd = addDays(weekStart, 7);
        final occ = data.occurrences(weekStart, weekEnd);
        final conflicts = ConflictDetector(
                campusByPrefix: data.campusPrefixes,
                travelMin: data.travelTimes)
            .find(occ);
        final flagged = <Occurrence>{
          for (final c in conflicts) ...[c.a, c.b]
        };
        final theme = Theme.of(context);

        List<Occurrence> onDay(DateTime d) =>
            occ.where((x) => sameDay(x.start, d)).toList();
        bool hasConflict(DateTime d) => onDay(d).any(flagged.contains);

        final days = _view == _CalView.day
            ? [_selected]
            : [for (var d = 0; d < 7; d++) addDays(weekStart, d)];

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Tuần trước',
                    onPressed: () => _moveWeek(-1),
                    icon: const Icon(LucideIcons.chevronLeft),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                          '${dm(weekStart)} – ${dm(addDays(weekStart, 6))}',
                          style: theme.textTheme.titleMedium),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tuần sau',
                    onPressed: () => _moveWeek(1),
                    icon: const Icon(LucideIcons.chevronRight),
                  ),
                ],
              ),
            ),
            TableCalendar<Occurrence>(
              firstDay: DateTime(2020),
              lastDay: DateTime(2100),
              focusedDay: _focused,
              calendarFormat: CalendarFormat.week,
              availableCalendarFormats: const {CalendarFormat.week: 'Tuần'},
              startingDayOfWeek: StartingDayOfWeek.monday,
              headerVisible: false,
              rowHeight: 56,
              selectedDayPredicate: (d) => sameDay(d, _selected),
              eventLoader: onDay,
              onDaySelected: (sel, foc) => setState(() {
                _selected = dateOnly(sel);
                _focused = foc;
              }),
              onPageChanged: (foc) => setState(() {
                _focused = foc;
                _selected = _clampToWeek(_selected, foc);
              }),
              daysOfWeekHeight: 28,
              calendarBuilders: CalendarBuilders<Occurrence>(
                dowBuilder: (ctx, day) => Center(
                    child: Text('T${day.weekday == 7 ? 'CN' : day.weekday}',
                        style: theme.textTheme.labelMedium)),
                defaultBuilder: (ctx, day, _) =>
                    _cell(theme, day, hasConflict(day)),
                todayBuilder: (ctx, day, _) =>
                    _cell(theme, day, hasConflict(day), today: true),
                selectedBuilder: (ctx, day, _) =>
                    _cell(theme, day, hasConflict(day), selected: true),
                markerBuilder: (ctx, day, events) {
                  if (events.isEmpty) return null;
                  final kinds =
                      <EventKind>{for (final e in events) e.event.kind}.take(4);
                  return Positioned(
                    bottom: 4,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final k in kinds)
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                                color: kindColor(k), shape: BoxShape.circle),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SegmentedButton<_CalView>(
                segments: const [
                  ButtonSegment(
                      value: _CalView.day,
                      label: Text('Ngày'),
                      icon: Icon(LucideIcons.calendarDays)),
                  ButtonSegment(
                      value: _CalView.week,
                      label: Text('Tuần'),
                      icon: Icon(LucideIcons.calendarRange)),
                ],
                selected: {_view},
                onSelectionChanged: (v) => setState(() => _view = v.first),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final d in days) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text('${weekdayName(d)} ${dm(d)}',
                          style: theme.textTheme.titleSmall),
                    ),
                    if (onDay(d).isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('Không có lịch',
                            style: theme.textTheme.bodySmall),
                      ),
                    for (final o in onDay(d))
                      OccurrenceTile(
                          o: o,
                          conflict: flagged.contains(o),
                          onTap: () => _details(context, o)),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _moveWeek(int delta) => setState(() {
        _focused = addDays(_focused, 7 * delta);
        _selected = addDays(_selected, 7 * delta);
      });

  /// Giữ ngày đang chọn nằm trong tuần vừa lướt tới (cùng thứ).
  DateTime _clampToWeek(DateTime sel, DateTime focused) =>
      addDays(startOfWeek(focused), sel.weekday - 1);

  Widget _cell(ThemeData theme, DateTime day, bool conflict,
      {bool today = false, bool selected = false}) {
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected
            ? scheme.primary
            : (today ? scheme.primary.withValues(alpha: 0.12) : null),
        border: conflict ? Border.all(color: FlowColors.alert, width: 2) : null,
      ),
      child: Text('${day.day}',
          style: TextStyle(color: selected ? scheme.onPrimary : null)),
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
              Text(
                  '${eventKindLabel(o.event.kind)} · ${weekdayName(o.start)} ${dm(o.start)} · ${hm(o.start)}–${hm(o.end)}'),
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
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => SourceViewerScreen(
                                    sourceId: o.event.sourceId!)));
                      },
                      icon: const Icon(LucideIcons.image),
                      label: const Text('Xem ảnh gốc'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final ok = await DeviceCalendarService()
                          .addToFirstWritable(o.event.title, o.start, o.end,
                              location: o.location);
                      messenger.showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'Đã ghi vào lịch điện thoại'
                              : 'Chưa ghi được. Kiểm tra quyền Lịch.')));
                    },
                    icon: const Icon(LucideIcons.calendarCheck),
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
