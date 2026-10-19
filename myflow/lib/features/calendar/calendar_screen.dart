import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/swap_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';
import 'event_detail_screen.dart';

enum _CalView { week, day }

const _dayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// Lịch tuần và ngày (B2, F2, A7): màu theo loại, ngày xung đột tô đỏ, sọc xám là giờ bận đọc từ lịch điện thoại.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _weekStart = startOfWeek(DateTime.now());
  DateTime _day = dateOnly(DateTime.now());
  _CalView _view = _CalView.week;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _moveWeek(int delta) => setState(() {
        _weekStart = addDays(_weekStart, 7 * delta);
        _day = addDays(_day, 7 * delta);
      });

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final weekEnd = addDays(_weekStart, 7);
        final occ = data.occurrences(_weekStart, weekEnd);
        if (occ.isEmpty && data.events.isEmpty) {
          return const Center(child: Text('Không có lịch'));
        }
        final conflicts = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes).find(occ);
        final flagged = <Occurrence>{
          for (final c in conflicts) ...[c.a, c.b]
        };
        final overlaps = conflicts.where((c) => c.reason == 'overlap').toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: FlowSegmented<_CalView>(
                values: const [_CalView.week, _CalView.day],
                labels: const ['Tuần', 'Ngày'],
                selected: _view,
                onChanged: (v) => setState(() => _view = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                IconButton(tooltip: 'Tuần trước', onPressed: () => _moveWeek(-1), icon: const Icon(LucideIcons.chevronLeft)),
                Expanded(
                  child: Text('${dm(_weekStart)} – ${dm(addDays(_weekStart, 6))}',
                      textAlign: TextAlign.center, style: context.text.titleSmall),
                ),
                IconButton(tooltip: 'Tuần sau', onPressed: () => _moveWeek(1), icon: const Icon(LucideIcons.chevronRight)),
                TextButton(
                  onPressed: () => setState(() {
                    _weekStart = startOfWeek(DateTime.now());
                    _day = dateOnly(DateTime.now());
                  }),
                  child: const Text('Hôm nay'),
                ),
                IconButton(
                  tooltip: 'Ghi sang lịch điện thoại',
                  icon: const Icon(LucideIcons.share),
                  onPressed: () => writeEventsToPhone(
                    context,
                    ref,
                    data.events
                        .where((e) =>
                            !e.isPrivate && e.kind != EventKind.event && (e.weekly || e.end.isAfter(DateTime.now())))
                        .toList(),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 108),
                children: [
                  if (_view == _CalView.week)
                    _WeekGrid(
                      weekStart: _weekStart,
                      occ: occ,
                      flagged: flagged,
                      data: data,
                      onDay: (d) => setState(() {
                        _day = d;
                        _view = _CalView.day;
                      }),
                    )
                  else
                    _DayView(
                      weekStart: _weekStart,
                      day: _day,
                      occ: occ,
                      flagged: flagged,
                      data: data,
                      onDay: (d) => setState(() => _day = d),
                    ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: const [
                    ToneChip('Buổi học', tone: Tone.klass),
                    ToneChip('Ca làm', tone: Tone.shift),
                    ToneChip('Thi, hạn', tone: Tone.deadline),
                    ToneChip('Nhóm', tone: Tone.group),
                    ToneChip('Bận từ điện thoại', icon: LucideIcons.calendarX),
                  ]),
                  if (overlaps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _WeekConflictCard(c: overlaps.first, count: overlaps.length),
                  ],
                  if (conflicts.any((c) => c.reason == 'travel'))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: NoteBox.text(
                        'Có buổi liền nhau ở hai cơ sở khác nhau. Chạm vào buổi viền đỏ để xem thời gian đi lại.',
                        icon: LucideIcons.footprints,
                        tone: Tone.deadline,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _WeekConflictCard extends StatelessWidget {
  const _WeekConflictCard({required this.c, required this.count});
  final Conflict c;
  final int count;

  @override
  Widget build(BuildContext context) {
    final shift = c.a.event.kind == EventKind.shift ? c.a : (c.b.event.kind == EventKind.shift ? c.b : null);
    return FlowCard(
      tone: Tone.alert,
      onTap: shift == null
          ? () => pushScreen(context, EventDetailScreen(eventId: c.a.event.id, focus: c.a.start))
          : () => pushScreen(context, SwapScreen(shiftEventId: shift.event.id, shiftStart: shift.start)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('$count xung đột tuần này', icon: LucideIcons.triangleAlert, tone: Tone.alert),
        const SizedBox(height: 4),
        Text(
          '${weekdayName(c.a.start)} ${dm(c.a.start)}: ${c.a.event.title} (${hm(c.a.start)}–${hm(c.a.end)}) đè '
          '${c.b.event.title} (${hm(c.b.start)}–${hm(c.b.end)}).${shift != null ? ' Bấm để nhờ đồng nghiệp trực thay.' : ''}',
          style: const TextStyle(fontSize: 13),
        ),
      ]),
    );
  }
}

/// Lưới tuần 7h–22h, mọi cột vừa khung.
class _WeekGrid extends StatelessWidget {
  const _WeekGrid(
      {required this.weekStart, required this.occ, required this.flagged, required this.data, required this.onDay});
  final DateTime weekStart;
  final List<Occurrence> occ;
  final Set<Occurrence> flagged;
  final AppData data;
  final ValueChanged<DateTime> onDay;

  static const startHour = 7;
  static const endHour = 22;
  static const hourH = 50.0;
  static const timeW = 30.0;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    final days = [for (var d = 0; d < 7; d++) addDays(weekStart, d)];
    final conflictDays = {for (final o in flagged) dateOnly(o.start)};
    final dueDays = {
      for (final t in data.myTasks)
        if (!t.done && t.due != null) dateOnly(t.due!)
    };
    return Container(
      decoration:
          BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
          child: Row(children: [
            const SizedBox(width: timeW),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onDay(days[i]),
                  child: _DayHead(
                    label: _dayShort[i],
                    day: days[i].day,
                    today: sameDay(days[i], now),
                    conflict: conflictDays.contains(days[i]),
                    due: dueDays.contains(days[i]),
                  ),
                ),
              ),
          ]),
        ),
        SizedBox(
          height: (endHour - startHour) * hourH,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: timeW,
              child: Stack(children: [
                for (var h = startHour + 1; h < endHour; h++)
                  Positioned(
                    top: (h - startHour) * hourH - 6,
                    right: 4,
                    child: Text('${h}h', style: TextStyle(fontSize: 9.5, color: p.ink3)),
                  ),
              ]),
            ),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayColumn(
                  day: days[i],
                  occ: occ.where((o) => sameDay(o.start, days[i])).toList(),
                  flagged: flagged,
                  conflictDay: conflictDays.contains(days[i]),
                  data: data,
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _DayHead extends StatelessWidget {
  const _DayHead(
      {required this.label, required this.day, required this.today, required this.conflict, required this.due});
  final String label;
  final int day;
  final bool today;
  final bool conflict;
  final bool due;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 5),
      child: Column(children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: conflict ? p.strong(Tone.alert) : p.ink2,
                fontWeight: conflict ? FontWeight.w700 : FontWeight.w400)),
        const SizedBox(height: 1),
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: today ? p.base(Tone.klass) : null,
            border: conflict ? Border.all(color: p.base(Tone.alert), width: 2) : null,
          ),
          child: Text('$day',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: today ? p.onAccent : p.ink)),
        ),
        SizedBox(
          height: 6,
          child: due
              ? Center(
                  child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: p.base(Tone.deadline), shape: BoxShape.circle)))
              : null,
        ),
      ]),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn(
      {required this.day, required this.occ, required this.flagged, required this.conflictDay, required this.data});
  final DateTime day;
  final List<Occurrence> occ;
  final Set<Occurrence> flagged;
  final bool conflictDay;
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    const sh = _WeekGrid.startHour;
    const eh = _WeekGrid.endHour;
    const hh = _WeekGrid.hourH;
    double y(DateTime t) {
      final m = (t.hour - sh) * 60 + t.minute + (sameDay(t, day) ? 0 : 24 * 60);
      return (m / 60 * hh).clamp(0, (eh - sh) * hh).toDouble();
    }

    final lanes = _lanes(occ);
    final now = DateTime.now();
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Container(
        decoration: BoxDecoration(
          color: conflictDay ? p.soft(Tone.alert).withValues(alpha: 0.55) : null,
          border: Border(left: BorderSide(color: p.line)),
        ),
        child: Stack(children: [
          for (var h = 1; h < eh - sh; h++)
            Positioned(top: h * hh, left: 0, right: 0, child: Container(height: 1, color: p.line)),
          for (final o in occ)
            if (y(o.end) - y(o.start) > 0)
              Positioned(
                top: y(o.start),
                height: (y(o.end) - y(o.start)).clamp(14, double.infinity).toDouble(),
                left: lanes[o]!.$1 * w / lanes[o]!.$2 + 1.5,
                width: w / lanes[o]!.$2 - 3,
                child: _EventBlock(o: o, conflict: flagged.contains(o)),
              ),
          _PhoneBusy(day: day, data: data, y: y),
          if (sameDay(day, now) && now.hour >= sh && now.hour < eh)
            Positioned(
              top: y(now) - 1,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Row(children: [
                  Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: p.base(Tone.alert), shape: BoxShape.circle)),
                  Expanded(child: Container(height: 2, color: p.base(Tone.alert))),
                ]),
              ),
            ),
        ]),
      );
    });
  }

  /// Chia làn cho các buổi chồng nhau: (làn, số làn của cụm).
  static Map<Occurrence, (int, int)> _lanes(List<Occurrence> list) {
    final sorted = [...list]..sort((a, b) => a.start.compareTo(b.start));
    final out = <Occurrence, (int, int)>{};
    var cluster = <Occurrence>[];
    var laneEnds = <DateTime>[];
    var clusterEnd = DateTime(0);
    void flush() {
      for (final o in cluster) {
        out[o] = (out[o]!.$1, laneEnds.length);
      }
      cluster = [];
      laneEnds = [];
    }

    for (final o in sorted) {
      if (cluster.isNotEmpty && !o.start.isBefore(clusterEnd)) flush();
      var lane = laneEnds.indexWhere((e) => !e.isAfter(o.start));
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(o.end);
      } else {
        laneEnds[lane] = o.end;
      }
      out[o] = (lane, 1);
      cluster.add(o);
      if (cluster.length == 1 || o.end.isAfter(clusterEnd)) clusterEnd = o.end;
    }
    flush();
    return out;
  }
}

class _EventBlock extends StatelessWidget {
  const _EventBlock({required this.o, required this.conflict});
  final Occurrence o;
  final bool conflict;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final private = o.event.isPrivate;
    final tone = kindTone(o.event.kind);
    final fg = private ? p.ink2 : p.strong(tone);
    return GestureDetector(
      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 3, 3, 3),
        decoration: BoxDecoration(
          color: private ? null : p.soft(tone),
          gradient: private
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: const Alignment(-0.6, -0.4),
                  colors: [p.surface3, p.surface3, p.surface2, p.surface2],
                  stops: const [0, 0.5, 0.5, 1],
                  tileMode: TileMode.repeated,
                )
              : null,
          borderRadius: BorderRadius.circular(6),
          border: Border(left: BorderSide(color: private ? p.ink3 : p.base(tone), width: 3)),
          boxShadow: conflict ? [BoxShadow(color: p.base(Tone.alert), spreadRadius: 1.5)] : null,
        ),
        child: Stack(children: [
          ClipRect(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: private ? 'Riêng tư\n' : '${o.event.title}\n',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 9.5, color: fg, height: 1.15)),
                TextSpan(
                    text: '${hm(o.start)}${o.location == null || private ? '' : '\n${o.location}'}',
                    style: TextStyle(fontSize: 9, color: fg, height: 1.15)),
              ]),
              overflow: TextOverflow.clip,
            ),
          ),
          if (o.changed)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                  width: 6, height: 6, decoration: BoxDecoration(color: p.base(Tone.suggest), shape: BoxShape.circle)),
            ),
        ]),
      ),
    );
  }
}

/// Khung bận đọc từ lịch điện thoại (chỉ giờ, không tiêu đề), vẽ sọc xám.
class _PhoneBusy extends StatelessWidget {
  const _PhoneBusy({required this.day, required this.data, required this.y});
  final DateTime day;
  final AppData data;
  final double Function(DateTime) y;

  @override
  Widget build(BuildContext context) {
    final ids = data.deviceCalendarIds;
    if (ids.isEmpty) return const SizedBox.shrink();
    final p = context.flow;
    return FutureBuilder<List<TimeRange>>(
      future: DeviceCalendarService().busy(ids, day, addDays(day, 1)).catchError((Object _) => <TimeRange>[]),
      builder: (context, snap) {
        final list = snap.data ?? const <TimeRange>[];
        return Stack(children: [
          for (final r in list)
            if (y(r.end) - y(r.start) > 0)
              Positioned(
                top: y(r.start),
                height: y(r.end) - y(r.start),
                left: 1.5,
                right: 1.5,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border(left: BorderSide(color: p.ink3, width: 3)),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: const Alignment(-0.6, -0.4),
                        colors: [
                          p.surface3.withValues(alpha: 0.8),
                          p.surface3.withValues(alpha: 0.8),
                          Colors.transparent,
                          Colors.transparent
                        ],
                        stops: const [0, 0.5, 0.5, 1],
                        tileMode: TileMode.repeated,
                      ),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Text('Bận', style: TextStyle(fontSize: 9, color: p.ink2)),
                  ),
                ),
              ),
        ]);
      },
    );
  }
}

class _DayView extends ConsumerWidget {
  const _DayView(
      {required this.weekStart,
      required this.day,
      required this.occ,
      required this.flagged,
      required this.data,
      required this.onDay});
  final DateTime weekStart;
  final DateTime day;
  final List<Occurrence> occ;
  final Set<Occurrence> flagged;
  final AppData data;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final list = occ.where((o) => sameDay(o.start, day)).toList()..sort((a, b) => a.start.compareTo(b.start));
    final dues = data.myTasks.where((t) => !t.done && t.due != null && sameDay(t.due!, day)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: sameDay(addDays(weekStart, i), day) ? p.soft(Tone.klass) : p.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: sameDay(addDays(weekStart, i), day) ? Colors.transparent : p.line),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onDay(addDays(weekStart, i)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      Text(_dayShort[i], style: TextStyle(fontSize: 11.5, color: p.ink2)),
                      Text('${addDays(weekStart, i).day}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: sameDay(addDays(weekStart, i), day) ? p.strong(Tone.klass) : p.ink)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
      SectionHeader('${weekdayName(day)}, ${dm(day)}'),
      if (list.isEmpty)
        EmptyState(
          icon: LucideIcons.calendarCheck,
          title: 'Ngày trống',
          message: 'Chưa có lớp hay ca nào.',
          actions: [
            ToneButton(
              label: 'Gõ nhanh một việc',
              icon: LucideIcons.keyboard,
              soft: true,
              onPressed: () => showQuickAddSheet(context, ref),
            ),
          ],
        )
      else
        ListGroup(children: [
          for (final o in list)
            OccurrenceTile(
              o: o,
              conflict: flagged.contains(o),
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
        ]),
      for (final t in dues)
        FlowCard(
          tone: Tone.deadline,
          margin: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Eyebrow('Hạn ${hm(t.due!)}', icon: LucideIcons.clipboardList, tone: Tone.deadline),
            const SizedBox(height: 4),
            Text(t.title, style: const TextStyle(fontSize: 13.5)),
          ]),
        ),
    ]);
  }
}
