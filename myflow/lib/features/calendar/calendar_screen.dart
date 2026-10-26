import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import '../../domain/week_load.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../widgets/kind_style.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/phone_calendar_write.dart';
import '../memory/memory_actions.dart';
import '../widgets/mascot.dart';
import '../tasks/task_editor_screen.dart';
import '../tasks/task_widgets.dart';
import '../widgets/ui.dart';
import 'event_detail_screen.dart';
import 'quick_create.dart';

/// Bốn chế độ của tab Lịch (V15 mục 2): Tuần (mặc định), Ngày, Tháng, Lịch trình. Việc nằm ở tab riêng;
/// không có Timeline dự án (A18).
enum CalView { week, day, month, agenda }

const _viewLabels = ['Tuần', 'Ngày', 'Tháng', 'Lịch trình'];

/// Bộ lọc theo loại (như bộ lọc thông minh của TickTick): mỗi nhóm màu một chip, chạm để ẩn hoặc hiện.
const _filters = <(Tone, String)>[
  (Tone.event, 'Cá nhân'),
  (Tone.shift, 'Công việc'),
  (Tone.klass, 'Học tập'),
  (Tone.deadline, 'Thi'),
  (Tone.group, 'Nhóm'),
];

/// Lịch (V15 mục 4.1): lưới giờ tuần/ngày (chạm giờ trống để tạo nhanh, nhấn giữ rồi kéo để chọn khoảng), tháng và
/// lịch trình. Lưới hiện 6h–24h, khoảng 0h–6h thu gọn thành một dải. Màu theo loại, ngày có xung đột tô đỏ, sọc xám
/// là giờ bận đọc từ lịch điện thoại; hạn của việc là một mốc cam (bật/tắt được), không chiếm giờ bận.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  CalView _view = CalView.week;
  DateTime _selected = dateOnly(DateTime.now());
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _night = false;
  final Set<Tone> _hidden = {};
  Timer? _tick;

  bool _shown(Occurrence o) => !_hidden.contains(kindTone(o.event.kind));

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
        CalView.day => _selected,
        _ => startOfWeek(_selected),
      };

  int get _rangeDays => _view == CalView.day ? 1 : 7;

  void _move(int dir) => setState(() {
        switch (_view) {
          case CalView.month:
            _month = DateTime(_month.year, _month.month + dir);
            _selected = DateTime(_month.year, _month.month, 1);
            if (_month.year == DateTime.now().year && _month.month == DateTime.now().month) {
              _selected = dateOnly(DateTime.now());
            }
          case CalView.week:
          case CalView.agenda:
            _selected = addDays(_selected, 7 * dir);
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
    ref.listen<String?>(calendarViewRequest, (_, v) {
      if (v == null) return;
      setState(() => _view = CalView.values.firstWhere((x) => x.name == v, orElse: () => _view));
      ref.read(calendarViewRequest.notifier).set(null);
    });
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
          _ViewTabs(selected: _view, onChanged: (v) => setState(() => _view = v)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 2),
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
                                !e.isDeadline &&
                                !e.lunar &&
                                (e.recurring || e.end.isAfter(DateTime.now())))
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
          _KindFilter(
            hidden: _hidden,
            tasks: data.calendarShowsTasks,
            onTasks: () async {
              final repo = await ref.read(repoProvider.future);
              await repo.setSetting('cal_tasks', data.calendarShowsTasks ? '0' : '1');
              ref.invalidate(appDataProvider);
            },
            phone: data.deviceCalendarIds.isNotEmpty && _view != CalView.month && _view != CalView.agenda,
            onToggle: (t) => setState(() => _hidden.contains(t) ? _hidden.remove(t) : _hidden.add(t)),
            onReset: () => setState(_hidden.clear),
          ),
          const SizedBox(height: 10),
          Expanded(
            // Vuốt ngang đổi tuần; ưu tiên cuộn dọc (ngưỡng vận tốc). Đổi chế độ xem thì mờ dần sang.
            child: GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() > 350) _move(v < 0 ? 1 : -1);
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                child: KeyedSubtree(
                  key: ValueKey(_view),
                  child: switch (_view) {
                    CalView.month => _monthBody(data),
                    CalView.agenda => _agendaBody(data),
                    _ => _gridBody(data),
                  },
                ),
              ),
            ),
          ),
        ]);
      },
    );
  }

  // ---------------- Lịch trình: danh sách theo ngày ----------------

  Widget _agendaBody(AppData data) {
    final now = DateTime.now();
    final start = startOfWeek(_selected);
    final occ = data.occurrences(start, addDays(start, 7)).where(_shown).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final load = WeekLoad.of(data.busyOccurrences(start, addDays(start, 7)).map((o) => o.range).toList(), start,
        threshold: data.theta);
    final flagged = {
      for (final c in ConflictDetector().find(occ)) ...[c.a, c.b]
    };
    final p = context.flow;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
      for (var i = 0; i < 7; i++)
        Builder(builder: (context) {
          final day = addDays(start, i);
          final list = occ.where((o) => sameDay(o.start, day)).toList();
          final dayTasks = data.calendarShowsTasks ? data.taskOccurrences(day, addDays(day, 1)) : const <TaskOcc>[];
          final isToday = sameDay(day, now);
          final l = load.days[i].load;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isToday ? p.base(Tone.klass) : p.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: isToday ? null : p.cardShadow,
                    ),
                    child: Text('${day.day}',
                        style:
                            TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: isToday ? p.onAccent : p.ink)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${weekdayName(day)}${isToday ? ' · hôm nay' : ''}',
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: isToday ? p.strong(Tone.klass) : p.ink)),
                      Muted(
                          list.isEmpty && dayTasks.isEmpty
                              ? 'Trống'
                              : '${list.length} lịch${dayTasks.isEmpty ? '' : ' · ${dayTasks.length} việc'} · bận ${(l * 100).round()}% giờ thức',
                          size: 12.5),
                    ]),
                  ),
                  SizedBox(
                    width: 54,
                    child: FlowBar(
                        value: l,
                        height: 6,
                        color: l > data.theta ? p.base(Tone.deadline) : p.base(Tone.klass).withValues(alpha: 0.55)),
                  ),
                ]),
              ),
              if (list.isNotEmpty)
                ListGroup(inset: 72, children: [
                  for (final o in list)
                    OccurrenceTile(
                      o: o,
                      now: now,
                      conflict: flagged.contains(o),
                      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
                    ),
                ]),
              if (dayTasks.isNotEmpty) ...[
                const SizedBox(height: 6),
                ListGroup(inset: 54, children: [for (final t in dayTasks) TaskTile(occ: t, now: now)]),
              ],
            ]),
          );
        }),
    ]);
  }

  // ---------------- Tháng: tường ảnh ----------------

  Widget _monthBody(AppData data) {
    final now = DateTime.now();
    final first = DateTime(_month.year, _month.month, 1);
    final gridStart = startOfWeek(first);
    final last = DateTime(_month.year, _month.month + 1, 0);
    final weeks = ((last.difference(gridStart).inDays + 1) / 7).ceil();
    final occ = data.occurrences(gridStart, addDays(gridStart, weeks * 7)).where(_shown).toList();
    final byDay = <DateTime, List<Occurrence>>{};
    for (final o in occ) {
      (byDay[dateOnly(o.start)] ??= []).add(o);
    }
    final clashDays = {for (final c in ConflictDetector().find(occ)) dateOnly(c.a.start)};
    final dueDays = <DateTime, int>{};
    for (final t in data.calendarShowsTasks
        ? data.taskOccurrences(gridStart, addDays(gridStart, weeks * 7)).where((t) => !t.done)
        : const <TaskOcc>[]) {
      dueDays[dateOnly(t.due)] = (dueDays[dateOnly(t.due)] ?? 0) + 1;
    }
    final dayOcc = (byDay[_selected] ?? const <Occurrence>[]).toList()..sort((a, b) => a.start.compareTo(b.start));
    final flagged = {
      for (final c in ConflictDetector().find(dayOcc)) ...[c.a, c.b]
    };
    final dayMoments = data.momentsOn(_selected);
    final p = context.flow;

    // Recap tháng (N3): khoảnh khắc, buổi hẹn đã qua, số nhóm đã gặp.
    final monthEnd = DateTime(_month.year, _month.month + 1);
    final monthMoments = data.moments.where((m) => !m.day.isBefore(first) && m.day.isBefore(monthEnd)).toList();
    final monthMeets = occ
        .where((o) =>
            o.event.kind == EventKind.meeting &&
            !o.start.isBefore(first) &&
            o.start.isBefore(monthEnd) &&
            o.end.isBefore(now))
        .toList();
    final teamsMet = {for (final o in monthMeets) o.event.teamId}..remove(null);
    final momentByDay = <DateTime, Moment>{};
    for (final m in monthMoments) {
      final k = dateOnly(m.day);
      final cur = momentByDay[k];
      if (cur == null || (cur.photoPath == null && m.photoPath != null)) momentByDay[k] = m;
    }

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
                    occ: (byDay[addDays(gridStart, w * 7 + i)] ?? const <Occurrence>[])
                        .where((o) => !o.event.isDeadline)
                        .toList(),
                    dues: dueDays[addDays(gridStart, w * 7 + i)] ?? 0,
                    moment: momentByDay[addDays(gridStart, w * 7 + i)],
                    clash: clashDays.contains(addDays(gridStart, w * 7 + i)),
                    onTap: () => setState(() => _selected = addDays(gridStart, w * 7 + i)),
                  ),
                ),
            ]),
        ]),
      ),
      const SizedBox(height: 12),
      FlowCard(
        child: CompanionSays(
          mood: CompanionMood.happy,
          size: 42,
          text: monthMoments.isEmpty
              ? 'Tháng ${_month.month} chưa có khoảnh khắc nào'
              : 'Tháng ${_month.month}: ${monthMoments.length} khoảnh khắc',
          sub: monthMeets.isEmpty
              ? 'Sau mỗi buổi hẹn, app hỏi “Hôm đó thế nào?”. Một tấm ảnh hoặc emoji là đủ.'
              : '${monthMeets.length} buổi hẹn đã qua, gặp ${teamsMet.length} nhóm. Ảnh nằm trong máy, không gửi đi đâu.',
        ),
      ),
      SectionHeader(dayLabel(_selected, now),
          count: dayOcc.isEmpty ? null : dayOcc.length,
          action: 'Xem theo giờ',
          onAction: () => setState(() => _view = CalView.day)),
      if (dayMoments.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in dayMoments)
              GestureDetector(
                onLongPress: () async {
                  if (await confirmDialog(context, 'Xoá khoảnh khắc này?', ok: 'Xoá', danger: true)) {
                    await deleteMoment(ref, m);
                  }
                },
                child: MomentThumb(m, size: 72, radius: 16),
              ),
          ]),
        ),
      if (dayOcc.isEmpty)
        FlowCard(
          child: Row(children: [
            const LeadIcon(LucideIcons.calendarCheck, tone: Tone.group),
            const SizedBox(width: 12),
            const Expanded(child: Muted('Ngày trống. Chưa có lịch nào.')),
            TextButton(
                onPressed: () =>
                    showQuickCreate(context, ref, start: DateTime(_selected.year, _selected.month, _selected.day, 9)),
                child: const Text('Tạo')),
          ]),
        )
      else
        ListGroup(inset: 72, children: [
          for (final o in dayOcc)
            OccurrenceTile(
              o: o,
              conflict: flagged.contains(o),
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
        ]),
      if (!_selected.isAfter(now))
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showMomentSheet(context, ref, day: _selected),
            icon: const Icon(LucideIcons.imagePlus, size: 18),
            label: Text('Thêm khoảnh khắc ${dayLabel(_selected, now).toLowerCase()}'),
          ),
        ),
      ..._conflictNotes(data, occ),
    ]);
  }

  // ---------------- Lưới giờ tuần/ngày ----------------

  Widget _gridBody(AppData data) {
    final start = _rangeStart;
    final days = [for (var d = 0; d < _rangeDays; d++) addDays(start, d)];
    final occ = data.occurrences(start, addDays(start, _rangeDays)).where(_shown).toList();
    final conflicts = ConflictDetector().find(occ);
    final flagged = <Occurrence>{
      for (final c in conflicts) ...[c.a, c.b]
    };
    final nightCount = occ.where((o) => o.start.hour < _TimeGrid.dayStart).length;
    final tasks = data.calendarShowsTasks
        ? data.taskOccurrences(start, addDays(start, _rangeDays)).where((t) => !t.done).toList()
        : const <TaskOcc>[];
    return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 120), children: [
      _TimeGrid(
        days: days,
        occ: occ,
        tasks: tasks,
        onCreate: (s, e) => showQuickCreate(context, ref, start: s, end: e),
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
      ..._conflictNotes(data, occ),
    ]);
  }

  List<Widget> _conflictNotes(AppData data, List<Occurrence> occ) {
    final overlaps = ConflictDetector().find(occ).where((c) => c.b.end.isAfter(DateTime.now())).toList();
    if (overlaps.isEmpty) return const [];
    final c = overlaps.first;
    return [
      const SizedBox(height: 12),
      FlowCard(
        tone: Tone.alert,
        onTap: () => pushScreen(context, EventDetailScreen(eventId: c.a.event.id, focus: c.a.start)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LeadIcon(LucideIcons.triangleAlert, tone: Tone.alert, background: context.flow.surface, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(overlaps.length == 1 ? 'Có 1 chỗ trùng giờ' : 'Có ${overlaps.length} chỗ trùng giờ',
                  style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Muted(
                  '${dayLabel(c.a.start, DateTime.now())}: ${c.a.event.title} (${hm(c.a.start)}) và ${c.b.event.title} '
                  '(${hm(c.b.start)}). Chỉ cảnh báo, bạn quyết định dời bên nào.',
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
    this.moment,
  });
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool today;
  final List<Occurrence> occ;
  final int dues;
  final bool clash;
  final VoidCallback onTap;
  final Moment? moment;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final sorted = [...occ]..sort((a, b) => a.start.compareTo(b.start));
    final shown = sorted.take(2).toList();
    final extra = sorted.length - shown.length + (dues > 0 ? 1 : 0);
    final m = moment;
    if (m != null && inMonth) {
      return Semantics(
        button: true,
        selected: selected,
        label: '${weekdayName(day)} ${dm(day)}: có khoảnh khắc, ${occ.length} lịch',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 80,
            margin: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: selected
                  ? Border.all(color: p.base(Tone.klass), width: 2)
                  : (today ? Border.all(color: p.base(Tone.klass), width: 1.5) : null),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              LayoutBuilder(builder: (_, c) => MomentThumb(m, size: c.maxWidth, radius: 10)),
              Positioned(
                top: 3,
                left: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(8)),
                  child: Text('${day.day}',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
              if (occ.isNotEmpty || dues > 0)
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                        color: dues > 0 ? p.base(Tone.deadline) : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black26)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }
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

/// Lưới giờ nhiều cột ngày. Giờ hiện: 6h–24h (thêm 0h–6h khi mở dải đêm).
class _TimeGrid extends StatelessWidget {
  const _TimeGrid({
    required this.days,
    required this.occ,
    required this.tasks,
    required this.onCreate,
    required this.flagged,
    required this.data,
    required this.showNight,
    required this.nightCount,
    required this.onToggleNight,
    required this.onDay,
  });
  final List<DateTime> days;
  final List<Occurrence> occ;
  final List<TaskOcc> tasks;

  /// Chạm hoặc kéo chọn khoảng giờ trống: mở hộp tạo nhanh với ngày giờ đã chọn.
  final void Function(DateTime start, DateTime end) onCreate;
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
    final dueDays = {for (final t in tasks) dateOnly(t.due)};
    final allDay = occ.where((o) => o.event.allDay).toList();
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
                      for (final o in allDay.where((o) => !dateOnly(o.start).isAfter(d) && o.end.isAfter(d)).take(1))
                        Container(
                          margin: const EdgeInsets.fromLTRB(2, 3, 2, 0),
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                          decoration: BoxDecoration(
                              color: p.soft(kindTone(o.event.kind)), borderRadius: BorderRadius.circular(4)),
                          child: Text(o.event.title,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              softWrap: false,
                              style: TextStyle(
                                  fontSize: 9.5, fontWeight: FontWeight.w800, color: p.strong(kindTone(o.event.kind)))),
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
                  occ: occ.where((o) => sameDay(o.start, d) && !o.event.allDay).toList(),
                  tasks: tasks.where((t) => sameDay(t.due, d)).toList(),
                  onCreate: onCreate,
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

class _DayColumnState extends State<_DayColumn> {
  /// Khoảng đang kéo chọn (phút từ 0h), để vẽ khối mờ xem trước.
  int? _selFrom;
  int? _selTo;

  /// Phút từ 0h tại toạ độ [dy], làm tròn xuống mốc 30 phút (mục 19.1, ý 23).
  int _minuteAt(double dy) {
    final m = widget.startHour * 60 + (dy / widget.hourH * 60).floor();
    return (m ~/ 30 * 30).clamp(widget.startHour * 60, _TimeGrid.endHour * 60 - 30);
  }

  DateTime _at(int minute) =>
      DateTime(widget.day.year, widget.day.month, widget.day.day).add(Duration(minutes: minute));

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final day = widget.day;
    final hourH = widget.hourH;
    final sh = widget.startHour;
    const eh = _TimeGrid.endHour;
    double y(DateTime t) {
      final m = (t.hour - sh) * 60 + t.minute + (sameDay(t, day) ? 0 : 24 * 60);
      return (m / 60 * hourH).clamp(0, (eh - sh) * hourH).toDouble();
    }

    double yMin(int minute) => ((minute - sh * 60) / 60 * hourH).clamp(0, (eh - sh) * hourH).toDouble();

    final lanes = _DayColumn._lanes(widget.occ);
    final now = DateTime.now();
    final selA = _selFrom == null ? null : (_selTo == null ? _selFrom! : (_selFrom! < _selTo! ? _selFrom! : _selTo!));
    final selB = _selFrom == null
        ? null
        : (_selTo == null ? _selFrom! + 60 : (_selFrom! < _selTo! ? _selTo! + 30 : _selFrom! + 30));
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Container(
        decoration: BoxDecoration(
          color: widget.conflictDay ? p.soft(Tone.alert).withValues(alpha: 0.4) : null,
          border: Border(left: BorderSide(color: p.line)),
        ),
        child: Stack(children: [
          // Nền nhận chạm: chạm giờ trống mở hộp tạo nhanh (mặc định 60 phút); nhấn giữ rồi kéo để chọn khoảng.
          // Nhấn giữ mới kéo được nên cuộn dọc/ngang không vô tình tạo lịch (CAL-06).
          Positioned.fill(
            child: Semantics(
              button: true,
              label: 'Giờ trống ${weekdayName(day)} ${dm(day)}. Chạm để tạo lịch tại giờ này.',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final m = _minuteAt(d.localPosition.dy);
                  setState(() => _selFrom = m);
                  Future.delayed(const Duration(milliseconds: 140), () {
                    if (mounted) setState(() => _selFrom = null);
                  });
                  widget.onCreate(_at(m), _at(m + 60));
                },
                onLongPressStart: (d) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selFrom = _minuteAt(d.localPosition.dy);
                    _selTo = _selFrom;
                  });
                },
                onLongPressMoveUpdate: (d) {
                  final m = _minuteAt(d.localPosition.dy);
                  if (m != _selTo) {
                    HapticFeedback.selectionClick();
                    setState(() => _selTo = m);
                  }
                },
                onLongPressEnd: (_) {
                  final a = selA, b = selB;
                  setState(() {
                    _selFrom = null;
                    _selTo = null;
                  });
                  if (a != null && b != null) widget.onCreate(_at(a), _at(b));
                },
              ),
            ),
          ),
          for (var h = 1; h < eh - sh; h++)
            Positioned(
                top: h * hourH, left: 0, right: 0, child: IgnorePointer(child: Container(height: 1, color: p.line))),
          if (selA != null && selB != null)
            Positioned(
              top: yMin(selA),
              height: (yMin(selB) - yMin(selA)).clamp(12, double.infinity).toDouble(),
              left: 2,
              right: 2,
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    color: p.soft(Tone.klass),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: p.base(Tone.klass), width: 1.5),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Text('${hmMin(selA)}–${hmMin(selB)}',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: p.strong(Tone.klass))),
                ),
              ),
            ),
          for (final o in widget.occ)
            if (y(o.end) - y(o.start) > 0)
              Positioned(
                top: y(o.start) + 1,
                height: (y(o.end) - y(o.start) - 2).clamp(16, double.infinity).toDouble(),
                left: lanes[o]!.$1 * w / lanes[o]!.$2 + 2,
                width: w / lanes[o]!.$2 - 4,
                child: _EventBlock(o: o, conflict: widget.flagged.contains(o), wide: widget.wide),
              ),
          _PhoneBusy(day: day, data: widget.data, y: y),
          for (final t in widget.tasks)
            if (t.due.hour >= sh)
              Positioned(
                top: (y(t.due) - 10).clamp(0, (eh - sh) * hourH - 20).toDouble(),
                left: 2,
                right: 2,
                height: 20,
                child: _TaskMark(t: t, wide: widget.wide),
              ),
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
}

class _DayColumn extends StatefulWidget {
  const _DayColumn({
    required this.day,
    required this.occ,
    required this.tasks,
    required this.onCreate,
    required this.flagged,
    required this.conflictDay,
    required this.data,
    required this.startHour,
    required this.hourH,
    required this.wide,
  });
  final DateTime day;
  final List<Occurrence> occ;
  final List<TaskOcc> tasks;
  final void Function(DateTime start, DateTime end) onCreate;
  final Set<Occurrence> flagged;
  final bool conflictDay;
  final AppData data;
  final int startHour;
  final double hourH;
  final bool wide;

  @override
  State<_DayColumn> createState() => _DayColumnState();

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

/// Mốc hạn của việc trên lưới giờ: một dải cam mảnh (việc không chiếm giờ bận), chạm để mở việc.
class _TaskMark extends StatelessWidget {
  const _TaskMark({required this.t, required this.wide});
  final TaskOcc t;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Tooltip(
      message: 'Hạn ${hm(t.due)} · ${t.task.title}',
      child: GestureDetector(
        onTap: () => pushScreen(context, TaskEditorScreen(task: t.task, occ: t)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: p.base(Tone.deadline),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(children: [
            Icon(LucideIcons.circleCheckBig, size: 11, color: p.onBase(Tone.deadline)),
            const SizedBox(width: 3),
            Expanded(
              child: Text(wide ? 'Hạn ${hm(t.due)} · ${t.task.title}' : hm(t.due),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: TextStyle(
                      fontSize: wide ? 11 : 9.5, fontWeight: FontWeight.w800, color: p.onBase(Tone.deadline))),
            ),
          ]),
        ),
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

/// Hàng chip lọc theo loại, cũng là chú thích màu. Chip sáng là đang hiện; chạm để ẩn loại đó trên mọi chế độ xem.
class _KindFilter extends StatelessWidget {
  const _KindFilter({
    required this.hidden,
    required this.onToggle,
    required this.onReset,
    required this.tasks,
    required this.onTasks,
    this.phone = false,
  });
  final Set<Tone> hidden;
  final ValueChanged<Tone> onToggle;
  final VoidCallback onReset;

  /// Hiện mốc hạn của việc trên lịch (A06); lưu trong Cài đặt.
  final bool tasks;
  final VoidCallback onTasks;

  /// Thêm chú thích sọc xám "Bận từ điện thoại" (chỉ là chú thích, không lọc).
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget chip(Tone t, String label, {bool? isOn, VoidCallback? onTap, IconData? icon}) {
      final on = isOn ?? !hidden.contains(t);
      return Semantics(
        button: true,
        toggled: on,
        label: label,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            (onTap ?? () => onToggle(t))();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? p.soft(t) : p.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: on ? Colors.transparent : p.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null)
                Icon(icon, size: 13, color: on ? p.strong(t) : p.ink3)
              else
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: on ? p.base(t) : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.base(t), width: 1.6),
                  ),
                ),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: on ? p.strong(t) : p.ink3,
                    decoration: on ? null : TextDecoration.lineThrough,
                    decorationColor: p.ink3,
                  )),
            ]),
          ),
        ),
      );
    }

    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (hidden.isNotEmpty) ...[
            Semantics(
              button: true,
              label: 'Hiện tất cả loại',
              child: GestureDetector(
                onTap: onReset,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.filterX, size: 14, color: p.paper),
                    const SizedBox(width: 5),
                    Text('Hiện tất cả', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.paper)),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          for (final (t, label) in _filters) ...[chip(t, label), const SizedBox(width: 6)],
          chip(Tone.deadline, 'Hạn việc', isOn: tasks, onTap: onTasks, icon: LucideIcons.circleCheckBig),
          const SizedBox(width: 6),
          if (phone)
            Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.smartphone, size: 14, color: p.ink3),
                const SizedBox(width: 4),
                Text('Sọc xám: bận từ điện thoại',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.ink3)),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Thanh chế độ xem cuộn ngang (sáu chế độ không vừa một hàng trên điện thoại nhỏ).
class _ViewTabs extends StatelessWidget {
  const _ViewTabs({required this.selected, required this.onChanged});
  final CalView selected;
  final ValueChanged<CalView> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
        child: Row(children: [
          for (final v in CalView.values) ...[
            Semantics(
              button: true,
              selected: v == selected,
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v == selected ? p.ink : p.surface2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(_viewLabels[v.index],
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: v == selected ? FontWeight.w800 : FontWeight.w600,
                          color: v == selected ? p.paper : p.ink2)),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ]),
      ),
    );
  }
}
