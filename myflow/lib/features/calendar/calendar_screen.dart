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
import '../widgets/task_tile.dart';
import '../widgets/ui.dart';
import 'event_detail_screen.dart';

enum CalView { month, week, threeDay, day }

const _viewLabels = ['Tháng', 'Tuần', '3 ngày', 'Ngày'];

/// Lịch (màn 7): tháng kèm danh sách ngày, hoặc dòng thời gian tuần / 3 ngày / ngày.
/// Lịch lưu đủ 24 giờ: dòng thời gian hiện 6h–24h, khoảng 0h–6h thu gọn thành một dải bấm để mở.
/// Màu theo loại, ngày có xung đột viền đỏ, sọc xám là giờ bận đọc từ lịch điện thoại.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  CalView _view = CalView.month;
  DateTime _selected = dateOnly(DateTime.now());
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _night = false;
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

  /// Ngày đầu của dải đang xem trên dòng thời gian.
  DateTime get _rangeStart => switch (_view) {
        CalView.week => startOfWeek(_selected),
        _ => _selected,
      };

  int get _rangeDays => switch (_view) { CalView.week => 7, CalView.threeDay => 3, _ => 1 };

  void _move(int dir) => setState(() {
        switch (_view) {
          case CalView.month:
            _month = DateTime(_month.year, _month.month + dir);
            _selected = DateTime(_month.year, _month.month, 1);
            if (_month.year == DateTime.now().year && _month.month == DateTime.now().month) {
              _selected = dateOnly(DateTime.now());
            }
          case CalView.week:
            _selected = addDays(_selected, 7 * dir);
          case CalView.threeDay:
            _selected = addDays(_selected, 3 * dir);
          case CalView.day:
            _selected = addDays(_selected, dir);
        }
        _month = DateTime(_selected.year, _selected.month);
      });

  void _goToday() => setState(() {
        _selected = dateOnly(DateTime.now());
        _month = DateTime(_selected.year, _selected.month);
      });

  String _title() {
    if (_view == CalView.month) return 'Tháng ${_month.month}, ${_month.year}';
    final s = _rangeStart;
    final e = addDays(s, _rangeDays - 1);
    if (_rangeDays == 1) return '${weekdayName(s)}, ${dm(s)}';
    return s.month == e.month ? '${s.day}–${e.day} tháng ${s.month}' : '${dm(s)} – ${dm(e)}';
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final p = context.flow;
        final isNow = _view == CalView.month
            ? (_month.year == DateTime.now().year && _month.month == DateTime.now().month)
            : sameDay(_selected, DateTime.now());
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 4),
            child: Row(children: [
              IconButton(tooltip: 'Trước', onPressed: () => _move(-1), icon: const Icon(LucideIcons.chevronLeft)),
              Expanded(
                child: Text(_title(),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: p.ink)),
              ),
              IconButton(tooltip: 'Sau', onPressed: () => _move(1), icon: const Icon(LucideIcons.chevronRight)),
              if (!isNow)
                TextButton(onPressed: _goToday, child: const Text('Hôm nay'))
              else
                PopupMenuButton<String>(
                  tooltip: 'Thêm',
                  icon: Icon(LucideIcons.ellipsisVertical, color: p.ink2),
                  onSelected: (v) {
                    if (v == 'write') {
                      writeEventsToPhone(
                        context,
                        ref,
                        data.events
                            .where((e) =>
                                !e.isPrivate &&
                                e.kind != EventKind.event &&
                                (e.weekly || e.end.isAfter(DateTime.now())))
                            .toList(),
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'write', child: Text('Ghi sang lịch điện thoại')),
                  ],
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: FlowSegmented<CalView>(
              values: CalView.values,
              labels: _viewLabels,
              selected: _view,
              onChanged: (v) => setState(() => _view = v),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() > 350) _move(v < 0 ? 1 : -1);
              },
              child: _view == CalView.month ? _monthBody(data) : _timelineBody(data),
            ),
          ),
        ]);
      },
    );
  }

  // ---------------- Tháng ----------------

  Widget _monthBody(AppData data) {
    final now = DateTime.now();
    final first = DateTime(_month.year, _month.month, 1);
    final gridStart = startOfWeek(first);
    final last = DateTime(_month.year, _month.month + 1, 0);
    final weeks = ((last.difference(gridStart).inDays + 1) / 7).ceil();
    final occ = data.occurrences(gridStart, addDays(gridStart, weeks * 7));
    final byDay = <DateTime, List<Occurrence>>{};
    for (final o in occ) {
      (byDay[dateOnly(o.start)] ??= []).add(o);
    }
    final clashDays = {
      for (final c in ConflictDetector().find(occ).where((c) => c.reason == 'overlap')) dateOnly(c.a.start)
    };
    final dueDays = <DateTime, int>{};
    for (final t in data.myTasks) {
      if (!t.done && t.due != null) dueDays[dateOnly(t.due!)] = (dueDays[dateOnly(t.due!)] ?? 0) + 1;
    }
    final dayOcc = (byDay[_selected] ?? const <Occurrence>[]).toList()..sort((a, b) => a.start.compareTo(b.start));
    final detector = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes);
    final flagged = {
      for (final c in detector.find(dayOcc)) ...[c.a, c.b]
    };
    final dayTasks = data.myTasks.where((t) => t.due != null && sameDay(t.due!, _selected)).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final p = context.flow;

    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 120), children: [
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Column(children: [
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(weekdayShort[i],
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700, color: i >= 5 ? p.strong(Tone.alert) : p.ink3)),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          for (var w = 0; w < weeks; w++)
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _MonthCell(
                    day: addDays(gridStart, w * 7 + i),
                    inMonth: addDays(gridStart, w * 7 + i).month == _month.month,
                    selected: sameDay(addDays(gridStart, w * 7 + i), _selected),
                    today: sameDay(addDays(gridStart, w * 7 + i), now),
                    occ: byDay[addDays(gridStart, w * 7 + i)] ?? const [],
                    dues: dueDays[addDays(gridStart, w * 7 + i)] ?? 0,
                    clash: clashDays.contains(addDays(gridStart, w * 7 + i)),
                    onTap: () => setState(() => _selected = addDays(gridStart, w * 7 + i)),
                  ),
                ),
            ]),
        ]),
      ),
      SectionHeader(dayLabel(_selected, now),
          count: dayOcc.length + dayTasks.length == 0 ? null : dayOcc.length + dayTasks.length,
          action: 'Xem theo giờ',
          onAction: () => setState(() => _view = CalView.day)),
      if (dayOcc.isEmpty && dayTasks.isEmpty)
        EmptyState(
          icon: LucideIcons.calendarCheck,
          tone: Tone.group,
          title: 'Ngày trống',
          message: 'Chưa có lịch hay việc nào.',
          actions: [
            ToneButton(
              label: 'Thêm nhanh',
              icon: LucideIcons.plus,
              soft: true,
              onPressed: () => showQuickAddSheet(context, ref),
            ),
          ],
        )
      else ...[
        if (dayOcc.isNotEmpty)
          ListGroup(inset: 72, children: [
            for (final o in dayOcc)
              OccurrenceTile(
                o: o,
                conflict: flagged.contains(o),
                onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
              ),
          ]),
        if (dayTasks.isNotEmpty) ...[
          const SizedBox(height: 10),
          ListGroup(inset: 48, children: [for (final t in dayTasks) TaskTile(t: t, data: data, now: now)]),
        ],
      ],
      ..._conflictNotes(data, occ),
    ]);
  }

  // ---------------- Dòng thời gian ----------------

  Widget _timelineBody(AppData data) {
    final start = _rangeStart;
    final days = [for (var d = 0; d < _rangeDays; d++) addDays(start, d)];
    final occ = data.occurrences(start, addDays(start, _rangeDays));
    final conflicts = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes).find(occ);
    final flagged = <Occurrence>{
      for (final c in conflicts) ...[c.a, c.b]
    };
    final nightCount = occ.where((o) => o.start.hour < _Timeline.dayStart).length;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 120), children: [
      _Timeline(
        days: days,
        occ: occ,
        flagged: flagged,
        data: data,
        showNight: _night,
        nightCount: nightCount,
        onToggleNight: () => setState(() => _night = !_night),
        onDay: (d) => setState(() {
          _selected = d;
          _view = CalView.day;
        }),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: const [
        ToneChip('Buổi học', tone: Tone.klass),
        ToneChip('Ca làm', tone: Tone.shift),
        ToneChip('Thi', tone: Tone.deadline),
        ToneChip('Hẹn nhóm', tone: Tone.group),
        ToneChip('Sự kiện', tone: Tone.suggest),
      ]),
      ..._conflictNotes(data, occ),
    ]);
  }

  List<Widget> _conflictNotes(AppData data, List<Occurrence> occ) {
    final conflicts = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes).find(occ);
    final overlaps = conflicts.where((c) => c.reason == 'overlap' && c.b.end.isAfter(DateTime.now())).toList();
    if (overlaps.isEmpty) return const [];
    final c = overlaps.first;
    final shift = c.a.event.kind == EventKind.shift ? c.a : (c.b.event.kind == EventKind.shift ? c.b : null);
    return [
      const SizedBox(height: 12),
      FlowCard(
        tone: Tone.alert,
        onTap: shift == null
            ? () => pushScreen(context, EventDetailScreen(eventId: c.a.event.id, focus: c.a.start))
            : () => pushScreen(context, SwapScreen(shiftEventId: shift.event.id, shiftStart: shift.start)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LeadIcon(LucideIcons.triangleAlert, tone: Tone.alert, background: context.flow.surface, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(overlaps.length == 1 ? 'Có 1 chỗ trùng giờ' : 'Có ${overlaps.length} chỗ trùng giờ',
                  style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Muted(
                  '${dayLabel(c.a.start, DateTime.now())}: ${c.a.event.title} (${hm(c.a.start)}) và ${c.b.event.title} '
                  '(${hm(c.b.start)}).${shift != null ? ' Bấm để nhờ đồng nghiệp trực thay.' : ''}',
                  size: 13),
            ]),
          ),
        ]),
      ),
    ];
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.today,
    required this.occ,
    required this.dues,
    required this.clash,
    required this.onTap,
  });
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool today;
  final List<Occurrence> occ;
  final int dues;
  final bool clash;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final sorted = [...occ]..sort((a, b) => a.start.compareTo(b.start));
    final shown = sorted.take(2).toList();
    final extra = sorted.length - shown.length + (dues > 0 ? 1 : 0);
    return Semantics(
      button: true,
      selected: selected,
      label: '${weekdayName(day)} ${dm(day)}: ${occ.length} lịch${dues > 0 ? ', $dues hạn' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 80,
          margin: const EdgeInsets.all(1.5),
          padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
          decoration: BoxDecoration(
            color: selected ? p.soft(Tone.klass) : null,
            borderRadius: BorderRadius.circular(12),
            border: clash ? Border.all(color: p.base(Tone.alert), width: 1.4) : null,
          ),
          clipBehavior: Clip.hardEdge,
          // Ô hẹp: nội dung thừa bị cắt gọn thay vì tràn (chữ phóng to vẫn an toàn).
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: double.infinity,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: today ? p.base(Tone.klass) : null, shape: BoxShape.circle),
                child: Text('${day.day}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: today || selected ? FontWeight.w800 : FontWeight.w600,
                      color: today ? p.onAccent : (inMonth ? p.ink : p.ink3.withValues(alpha: 0.6)),
                    )),
              ),
              const SizedBox(height: 2),
              for (final o in shown)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                  decoration: BoxDecoration(
                    color: o.event.isPrivate ? p.surface2 : p.soft(kindTone(o.event.kind)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(o.event.isPrivate ? 'Riêng tư' : o.event.title,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: TextStyle(
                          fontSize: 9.5,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: o.event.isPrivate ? p.ink2 : p.strong(kindTone(o.event.kind)))),
                ),
              if (extra > 0)
                Text(dues > 0 && sorted.length <= 2 ? '$dues hạn' : '+$extra',
                    style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: dues > 0 ? p.strong(Tone.deadline) : p.ink3)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Dòng thời gian nhiều cột ngày. Giờ hiện: 6h–24h (thêm 0h–6h khi mở dải đêm).
class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.days,
    required this.occ,
    required this.flagged,
    required this.data,
    required this.showNight,
    required this.nightCount,
    required this.onToggleNight,
    required this.onDay,
  });
  final List<DateTime> days;
  final List<Occurrence> occ;
  final Set<Occurrence> flagged;
  final AppData data;
  final bool showNight;
  final int nightCount;
  final VoidCallback onToggleNight;
  final ValueChanged<DateTime> onDay;

  static const dayStart = 6;
  static const endHour = 24;
  static const timeW = 38.0;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    final startHour = showNight ? 0 : dayStart;
    final hourH = days.length == 1 ? 64.0 : 56.0;
    final conflictDays = {for (final o in flagged) dateOnly(o.start)};
    final dueDays = {
      for (final t in data.myTasks)
        if (!t.done && t.due != null) dateOnly(t.due!)
    };
    return Container(
      decoration:
          BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        // Đầu cột ngày
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
          child: Row(children: [
            const SizedBox(width: timeW),
            for (final d in days)
              Expanded(
                child: InkWell(
                  onTap: days.length == 1 ? null : () => onDay(d),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(children: [
                      Text(days.length == 1 ? weekdayName(d) : shortWeekday(d),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: conflictDays.contains(d) ? p.strong(Tone.alert) : p.ink3)),
                      const SizedBox(height: 3),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: sameDay(d, now) ? p.base(Tone.klass) : null,
                          border: conflictDays.contains(d) ? Border.all(color: p.base(Tone.alert), width: 2) : null,
                        ),
                        child: Text('${d.day}',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: sameDay(d, now) ? p.onAccent : p.ink)),
                      ),
                      const SizedBox(height: 3),
                      SizedBox(
                        height: 5,
                        child: dueDays.contains(d)
                            ? Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(color: p.base(Tone.deadline), shape: BoxShape.circle))
                            : null,
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        // Dải đêm 0h–6h, thu gọn mặc định
        InkWell(
          onTap: onToggleNight,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: p.surface2, border: Border(bottom: BorderSide(color: p.line))),
            child: Row(children: [
              Icon(LucideIcons.moon, size: 15, color: p.ink3),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  showNight
                      ? 'Ẩn 0:00–6:00'
                      : (nightCount == 0 ? '0:00–6:00 · không có lịch' : '0:00–6:00 · $nightCount lịch, chạm để xem'),
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: nightCount > 0 && !showNight ? p.strong(Tone.klass) : p.ink3),
                ),
              ),
              Icon(showNight ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: p.ink3),
            ]),
          ),
        ),
        SizedBox(
          height: (endHour - startHour) * hourH,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: timeW,
              child: Stack(children: [
                for (var h = startHour + 1; h < endHour; h++)
                  Positioned(
                    top: (h - startHour) * hourH - 7,
                    right: 6,
                    child: Text('$h:00', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.ink3)),
                  ),
              ]),
            ),
            for (final d in days)
              Expanded(
                child: _DayColumn(
                  day: d,
                  occ: occ.where((o) => sameDay(o.start, d)).toList(),
                  flagged: flagged,
                  conflictDay: conflictDays.contains(d),
                  data: data,
                  startHour: startHour,
                  hourH: hourH,
                  wide: days.length <= 3,
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.occ,
    required this.flagged,
    required this.conflictDay,
    required this.data,
    required this.startHour,
    required this.hourH,
    required this.wide,
  });
  final DateTime day;
  final List<Occurrence> occ;
  final Set<Occurrence> flagged;
  final bool conflictDay;
  final AppData data;
  final int startHour;
  final double hourH;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final sh = startHour;
    const eh = _Timeline.endHour;
    double y(DateTime t) {
      final m = (t.hour - sh) * 60 + t.minute + (sameDay(t, day) ? 0 : 24 * 60);
      return (m / 60 * hourH).clamp(0, (eh - sh) * hourH).toDouble();
    }

    final lanes = _lanes(occ);
    final now = DateTime.now();
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Container(
        decoration: BoxDecoration(
          color: conflictDay ? p.soft(Tone.alert).withValues(alpha: 0.4) : null,
          border: Border(left: BorderSide(color: p.line)),
        ),
        child: Stack(children: [
          for (var h = 1; h < eh - sh; h++)
            Positioned(top: h * hourH, left: 0, right: 0, child: Container(height: 1, color: p.line)),
          for (final o in occ)
            if (y(o.end) - y(o.start) > 0)
              Positioned(
                top: y(o.start) + 1,
                height: (y(o.end) - y(o.start) - 2).clamp(16, double.infinity).toDouble(),
                left: lanes[o]!.$1 * w / lanes[o]!.$2 + 2,
                width: w / lanes[o]!.$2 - 4,
                child: _EventBlock(o: o, conflict: flagged.contains(o), wide: wide),
              ),
          _PhoneBusy(day: day, data: data, y: y),
          if (sameDay(day, now) && now.hour >= sh)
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

/// Khối một buổi trên dòng thời gian. Hẹp quá thì chỉ hiện màu (không dồn chữ), chạm để xem chi tiết.
class _EventBlock extends StatelessWidget {
  const _EventBlock({required this.o, required this.conflict, required this.wide});
  final Occurrence o;
  final bool conflict;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final private = o.event.isPrivate;
    final tone = kindTone(o.event.kind);
    final fg = private ? p.ink2 : p.strong(tone);
    return Tooltip(
      message: '${private ? 'Riêng tư' : o.event.title} · ${hm(o.start)}–${hm(o.end)}',
      child: GestureDetector(
        onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
        child: LayoutBuilder(builder: (context, c) {
          final showText = c.maxWidth >= 34;
          final showMeta = c.maxHeight >= 34 && c.maxWidth >= 44;
          return Container(
            padding: EdgeInsets.fromLTRB(showText ? 5 : 0, 3, 3, 2),
            decoration: BoxDecoration(
              color: private ? p.surface2 : p.soft(tone),
              borderRadius: BorderRadius.circular(7),
              border: Border(
                left: BorderSide(color: conflict ? p.base(Tone.alert) : (private ? p.ink3 : p.base(tone)), width: 3),
              ),
              boxShadow:
                  conflict ? [BoxShadow(color: p.base(Tone.alert).withValues(alpha: 0.9), spreadRadius: 1)] : null,
            ),
            child: Stack(children: [
              if (showText)
                ClipRect(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(private ? 'Riêng tư' : o.event.title,
                        maxLines: c.maxHeight >= 48 ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontWeight: FontWeight.w800, fontSize: wide ? 12 : 10, color: fg, height: 1.2)),
                    if (showMeta)
                      Text('${hm(o.start)}${o.location == null || private ? '' : ' · ${o.location}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: wide ? 11 : 9.5, color: fg, height: 1.2)),
                  ]),
                ),
              if (o.changed)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: p.base(Tone.suggest), shape: BoxShape.circle)),
                ),
            ]),
          );
        }),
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
                left: 2,
                right: 2,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(7),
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
                    child: Text('Bận', style: TextStyle(fontSize: 9.5, color: p.ink2)),
                  ),
                ),
              ),
        ]);
      },
    );
  }
}
