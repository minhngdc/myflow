import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/ask_answer_screen.dart';
import '../groups/reschedule_sheet.dart';
import '../groups/swap_screen.dart';
import '../groups/team_detail_screen.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../review/review_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/task_tile.dart';
import '../widgets/ui.dart';

/// Màn Hôm nay (F1): dải tuần, việc cần chú ý, buổi tiếp theo, Bây giờ làm gì, lịch và việc trong ngày.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  DateTime _day = dateOnly(DateTime.now());
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // "còn 25 phút", "Đang diễn ra"… cập nhật mỗi phút; sang ngày mới thì về hôm nay.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() {
        final today = dateOnly(DateTime.now());
        if (_day.isBefore(today)) _day = today;
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final profile = Profile.of(data.profile);
        if (data.events.isEmpty && data.tasks.isEmpty) {
          return _EmptyToday(
            profile: profile,
            onPickImage: () => pickAndCapture(context, ref),
            onQuickAdd: () => showQuickAddSheet(context, ref),
            onEnableDeviceCalendar: () => _enableDeviceCalendar(context, ref),
          );
        }
        return _TodayBody(data: data, profile: profile, day: _day, onDay: (d) => setState(() => _day = d));
      },
    );
  }
}

class _TodayBody extends ConsumerWidget {
  const _TodayBody({required this.data, required this.profile, required this.day, required this.onDay});
  final AppData data;
  final Profile profile;
  final DateTime day;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = dateOnly(now);
    final isToday = sameDay(day, today);
    final week = data.occurrences(today, addDays(today, 7));
    final upcoming = week.where((o) => o.end.isAfter(now)).toList();

    Occurrence? firstOf(bool Function(Occurrence) test) {
      for (final o in upcoming) {
        if (test(o)) return o;
      }
      return null;
    }

    final sessionKinds = profile.usesShifts && !profile.usesPhoneCalendar
        ? {EventKind.shift}
        : {EventKind.klass, EventKind.exam, if (profile.usesShifts) EventKind.shift};
    final next = firstOf((o) => sessionKinds.contains(o.event.kind) && !o.event.isPrivate) ??
        firstOf((o) => !o.event.isPrivate && o.event.kind != EventKind.meeting);

    final detector = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes);
    final conflicts = detector.find(upcoming);
    final overlaps = conflicts
        .where(
            (c) => c.reason == 'overlap' && c.a.event.kind != EventKind.meeting && c.b.event.kind != EventKind.meeting)
        .toList();
    final travel = conflicts.where((c) => c.reason == 'travel').toList();
    final meetingClashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(today, 14)));

    final mine = data.myTasks;
    final busy = data.occurrences(now, now.add(const Duration(days: 14))).map((o) => o.range).toList();
    final planner = Planner();
    final overloaded = planner.edf(mine, busy, now, k: data.kFactor).where((c) => c.overloaded).toList();
    final slots = planner.freeSlots(busy, now, addDays(today, 2));
    final slot = slots.isEmpty ? null : slots.first;
    final ranked = slot == null ? <ScoredTask>[] : planner.nowWhat(mine, slot, now, k: data.kFactor);
    final overdue = mine.where((t) => !t.done && t.due != null && t.due!.isBefore(now)).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));

    final dayOcc = data.occurrences(day, addDays(day, 1))..sort((a, b) => a.start.compareTo(b.start));
    final flagged = {
      for (final c in detector.find(dayOcc)) ...[c.a, c.b]
    };
    final dayTasks = mine
        .where((t) => !t.done && t.due != null && sameDay(t.due!, day) && !(isToday && t.due!.isBefore(now)))
        .toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final doneToday = isToday ? mine.where((t) => t.done && t.due != null && sameDay(t.due!, day)).length : 0;

    Occurrence? exam;
    for (final o in data.occurrences(now, addDays(today, 21))) {
      if (o.event.kind == EventKind.exam && o.start.isAfter(now)) {
        exam = o;
        break;
      }
    }
    final meetings = data
        .occurrences(now, addDays(today, 14))
        .where((o) => o.event.kind == EventKind.meeting && o.end.isAfter(now))
        .take(2)
        .toList();
    final changed = data.occurrences(today, addDays(today, 14)).where((o) => o.changed && o.end.isAfter(now)).toList();
    final cancels = data.exceptions
        .where((x) =>
            x.action == 'cancel' && !x.originalDate.isBefore(today) && x.originalDate.isBefore(addDays(today, 14)))
        .toList();

    // ---- Cần chú ý: gom mọi cảnh báo vào một thẻ gọn ----
    final alerts = <Widget>[
      for (final c in overlaps.take(2)) _ConflictRow(c: c),
      for (final c in travel.take(1))
        _AlertRow(
          icon: LucideIcons.footprints,
          tone: Tone.deadline,
          title: 'Có thể không kịp di chuyển',
          sub: '${c.a.event.title} xong ${hm(c.a.end)} ở ${c.a.location}, ${c.b.event.title} bắt đầu ${hm(c.b.start)} '
              'ở ${c.b.location}. Đi mất khoảng ${c.needMin} phút.',
          onTap: () => pushScreen(context, EventDetailScreen(eventId: c.b.event.id, focus: c.b.start)),
        ),
      for (final c in meetingClashes.take(1))
        _AlertRow(
          icon: LucideIcons.calendarSync,
          tone: Tone.alert,
          title: '${c.a.event.title} trùng ${c.b.event.title}',
          sub: '${whenLabel(c.a.start, now)}. Gửi lời xin dời, nhóm không thấy lý do.',
          action: 'Xin dời',
          onTap: () => showRescheduleSheet(context, c.a, data.myName),
        ),
      if (overloaded.isNotEmpty)
        _AlertRow(
          icon: LucideIcons.trendingUp,
          tone: Tone.alert,
          title: 'Không đủ giờ trước hạn ${overloaded.first.task.title}',
          sub: 'Thiếu khoảng ${minutesText(overloaded.first.deficitMin)}. Xem kế hoạch tuần để dời bớt.',
          onTap: () => pushScreen(context, const PlanScreen()),
        ),
    ];

    final news = changed.length + cancels.length;
    final greet = StringBuffer();
    final sessionsToday =
        data.occurrences(today, addDays(today, 1)).where((o) => sessionKinds.contains(o.event.kind)).length;
    greet.write(
        sessionsToday == 0 ? 'Hôm nay không có ${profile.session}' : 'Hôm nay có $sessionsToday ${profile.session}');
    final dueToday = mine.where((t) => !t.done && t.due != null && sameDay(t.due!, now)).length;
    if (dueToday > 0) greet.write(', $dueToday việc đến hạn');
    if (news > 0) greet.write(', $news thay đổi mới');
    greet.write('.');

    return FlowList(top: 0, children: [
      _WeekStrip(data: data, selected: day, onDay: onDay),
      const SizedBox(height: 10),
      if (isToday) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Muted(greet.toString(), size: 14)),

      if (isToday && data.pending.isNotEmpty) _ReviewBanner(count: data.pending.length),

      if (isToday && alerts.isNotEmpty)
        FlowCard(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              child: Eyebrow('Cần chú ý · ${alerts.length}', icon: LucideIcons.bellRing, tone: Tone.alert),
            ),
            ...alerts,
          ]),
        ),

      if (isToday && next != null) _NextHero(o: next, now: now, profile: profile),

      if (isToday) _NowCard(slot: slot, ranked: ranked, overdue: overdue, now: now, k: data.kFactor),

      // ---- Lịch trong ngày ----
      SectionHeader(isToday ? 'Lịch hôm nay' : 'Lịch ${dayLabel(day, now).toLowerCase()}',
          count: dayOcc.isEmpty ? null : dayOcc.length,
          action: 'Mở lịch',
          onAction: () => ref.read(homeTabProvider.notifier).go(1)),
      if (dayOcc.isEmpty)
        FlowCard(
          child: Row(children: [
            const LeadIcon(LucideIcons.coffee, tone: Tone.group),
            const SizedBox(width: 12),
            Expanded(
                child: Muted(isToday ? 'Không còn lịch nào hôm nay. Tranh thủ làm việc nhé.' : 'Ngày này đang trống.')),
          ]),
        )
      else
        ListGroup(inset: 72, children: [
          for (final o in dayOcc)
            OccurrenceTile(
              o: o,
              now: now,
              conflict: flagged.contains(o),
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
        ]),

      // ---- Việc ----
      if (isToday && overdue.isNotEmpty) ...[
        SectionHeader('Quá hạn',
            count: overdue.length, action: 'Tất cả', onAction: () => ref.read(homeTabProvider.notifier).go(3)),
        ListGroup(inset: 48, children: [for (final t in overdue.take(3)) TaskTile(t: t, data: data, now: now)]),
      ],
      SectionHeader(isToday ? 'Việc hôm nay' : 'Việc đến hạn', count: dayTasks.isEmpty ? null : dayTasks.length),
      if (dayTasks.isEmpty)
        FlowCard(
          onTap: () => showQuickAddSheet(context, ref),
          child: Row(children: [
            LeadIcon(doneToday > 0 ? LucideIcons.partyPopper : LucideIcons.plus, tone: Tone.klass),
            const SizedBox(width: 12),
            Expanded(
              child: Muted(doneToday > 0
                  ? 'Xong hết $doneToday việc hôm nay. Thêm việc mới?'
                  : 'Không có việc đến hạn. Bấm để thêm nhanh.'),
            ),
          ]),
        )
      else
        ListGroup(inset: 48, children: [for (final t in dayTasks) TaskTile(t: t, data: data, now: now)]),

      // ---- Lịch thi ----
      if (isToday && exam != null) ...[
        const SectionHeader('Sắp thi'),
        FlowCard(
          onTap: () => pushScreen(context, EventDetailScreen(eventId: exam!.event.id, focus: exam.start)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const LeadIcon(LucideIcons.squarePen, tone: Tone.deadline),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(exam.event.title, style: context.text.titleMedium),
                  Muted('${whenLabel(exam.start, now)}${exam.location == null ? '' : ' · ${exam.location}'}'),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Countdown(target: exam.start),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => pushScreen(context, const PlanScreen(backward: true)),
              icon: const Icon(LucideIcons.target, size: 18),
              label: const Text('Lập lịch ôn tính lùi'),
            ),
          ]),
        ),
      ],

      // ---- Nhóm ----
      if (isToday && (meetings.isNotEmpty || data.inboxInvites.isNotEmpty)) ...[
        SectionHeader('Nhóm', action: 'Mở', onAction: () => ref.read(homeTabProvider.notifier).go(2)),
        for (final code in data.inboxInvites.take(1)) _InboxCard(code: code, from: data.settings['inbox_from']),
        if (meetings.isNotEmpty)
          ListGroup(inset: 72, children: [
            for (final o in meetings)
              OccurrenceTile(
                o: o,
                now: now,
                showDate: true,
                label: 'Đã chốt',
                onTap: () {
                  final t = o.event.teamId == null ? null : data.team(o.event.teamId!);
                  if (t != null) pushScreen(context, TeamDetailScreen(teamId: t.id));
                },
              ),
          ]),
      ],

      // ---- Thay đổi mới ----
      if (isToday && (changed.isNotEmpty || cancels.isNotEmpty)) ...[
        const SectionHeader('Thay đổi mới'),
        ListGroup(inset: 64, children: [
          for (final o in changed.take(4))
            ListRow(
              lead: LeadIcon(o.extra ? LucideIcons.circlePlus : LucideIcons.mapPin, tone: Tone.suggest),
              title: o.extra
                  ? '${o.event.title}: học bù ${dayLabel(o.start, now).toLowerCase()}'
                  : (o.location != o.event.location
                      ? '${o.event.title} đổi sang ${o.location}'
                      : '${o.event.title} đổi giờ ${hm(o.start)}'),
              subtitle: '${whenLabel(o.start, now)} · đã sửa đúng buổi',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
          for (final x in cancels.take(3))
            ListRow(
              lead: const LeadIcon(LucideIcons.calendarX, tone: Tone.suggest),
              title: '${_titleOf(data, x.eventId)} nghỉ ${dayLabel(x.originalDate, now).toLowerCase()}',
              subtitle: 'Theo thông báo · đã bỏ buổi này',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: x.eventId)),
            ),
        ]),
      ],
    ]);
  }

  static String _titleOf(AppData d, String id) {
    for (final e in d.events) {
      if (e.id == id) return e.title;
    }
    return 'Buổi học';
  }
}

/// Dải 7 ngày (kiểu TickTick): chấm xanh là có lịch, chấm vàng là có hạn, viền đỏ là có xung đột.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.data, required this.selected, required this.onDay});
  final AppData data;
  final DateTime selected;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    final monday = startOfWeek(now);
    final occ = data.occurrences(monday, addDays(monday, 7));
    final busyDays = {for (final o in occ) dateOnly(o.start)};
    final clashDays = {
      for (final c in ConflictDetector().find(occ).where((c) => c.reason == 'overlap')) dateOnly(c.a.start)
    };
    final dueDays = {
      for (final t in data.myTasks)
        if (!t.done && t.due != null) dateOnly(t.due!)
    };
    return Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Builder(builder: (context) {
            final d = addDays(monday, i);
            final sel = sameDay(d, selected);
            final today = sameDay(d, now);
            final fg = sel ? p.onAccent : (today ? p.strong(Tone.klass) : p.ink);
            return Semantics(
              button: true,
              selected: sel,
              label: '${weekdayName(d)} ${dm(d)}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onDay(d),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? p.base(Tone.klass) : (today ? p.soft(Tone.klass) : Colors.transparent),
                      borderRadius: BorderRadius.circular(16),
                      border: clashDays.contains(d) && !sel ? Border.all(color: p.base(Tone.alert), width: 1.5) : null,
                    ),
                    child: Column(children: [
                      Text(weekdayShort[i],
                          style:
                              TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sel ? p.onAccent : p.ink3)),
                      const SizedBox(height: 2),
                      Text('${d.day}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
                      const SizedBox(height: 3),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        _dot(busyDays.contains(d), sel ? Colors.white : p.base(Tone.klass)),
                        _dot(dueDays.contains(d), sel ? Brand.yellow : p.base(Tone.deadline)),
                      ]),
                    ]),
                  ),
                ),
              ),
            );
          }),
        ),
    ]);
  }

  Widget _dot(bool on, Color c) => on
      ? Container(
          width: 5,
          height: 5,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(color: c, shape: BoxShape.circle))
      : const SizedBox(width: 0, height: 5);
}

class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return FlowCard(
      tone: Tone.klass,
      onTap: () => pushScreen(context, const ReviewScreen()),
      child: Row(children: [
        LeadIcon(LucideIcons.inbox, tone: Tone.klass, background: p.surface),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$count mục chờ bạn duyệt', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const Muted('App đọc được từ ảnh và tin nhắn. Vuốt để nhận hoặc bỏ.', size: 13),
          ]),
        ),
        Icon(LucideIcons.chevronRight, color: p.strong(Tone.klass)),
      ]),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow(
      {required this.icon, required this.tone, required this.title, required this.sub, this.onTap, this.action});
  final IconData icon;
  final Tone tone;
  final String title;
  final String sub;
  final VoidCallback? onTap;
  final String? action;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LeadIcon(icon, tone: tone, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink, height: 1.3)),
              const SizedBox(height: 1),
              Muted(sub, size: 13),
            ]),
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child:
                  Text(action!, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.strong(tone))),
            )
          else
            Padding(
                padding: const EdgeInsets.only(top: 6), child: Icon(LucideIcons.chevronRight, size: 18, color: p.ink3)),
        ]),
      ),
    );
  }
}

class _ConflictRow extends ConsumerWidget {
  const _ConflictRow({required this.c});
  final Conflict c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shift = c.a.event.kind == EventKind.shift ? c.a : (c.b.event.kind == EventKind.shift ? c.b : null);
    final other = identical(shift, c.a) ? c.b : c.a;
    final first = shift == null ? c.a : other;
    final second = shift ?? c.b;
    return _AlertRow(
      icon: LucideIcons.triangleAlert,
      tone: Tone.alert,
      title: '${first.event.title} trùng ${second.event.title}',
      sub: '${dayLabel(c.a.start, DateTime.now())}: ${hm(first.start)}–${hm(first.end)} và '
          '${hm(second.start)}–${hm(second.end)}. App chỉ báo, không tự xoá.',
      action: shift != null ? 'Nhờ đổi ca' : null,
      onTap: shift != null
          ? () => pushScreen(context, SwapScreen(shiftEventId: shift.event.id, shiftStart: shift.start))
          : () => pushScreen(context, EventDetailScreen(eventId: first.event.id, focus: first.start)),
    );
  }
}

/// Thẻ nổi bật "Tiếp theo": buổi học, ca làm hoặc lịch thi gần nhất.
class _NextHero extends StatelessWidget {
  const _NextHero({required this.o, required this.now, required this.profile});
  final Occurrence o;
  final DateTime now;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final kind = o.event.kind;
    final inMin = o.start.difference(now).inMinutes;
    final live = inMin <= 0;
    final moved = o.changed && !o.extra && (o.location ?? '') != (o.event.location ?? '');
    final label = switch (kind) {
      EventKind.shift => 'Ca tiếp theo',
      EventKind.klass => 'Buổi học tiếp theo',
      EventKind.exam => 'Lịch thi',
      _ => 'Tiếp theo',
    };
    final when = live ? 'Đang diễn ra · xong lúc ${hm(o.end)}' : '${whenLabel(o.start, now)} · ${untilText(inMin)}';
    return HeroCard(
      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(kindIcon(kind), size: 16),
          const SizedBox(width: 6),
          Text(label.toUpperCase(),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
          const Spacer(),
          if (o.changed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: Brand.yellow, borderRadius: BorderRadius.circular(999)),
              child: Text(o.extra ? 'Học bù' : (moved ? 'Đổi phòng' : 'Đổi giờ'),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Brand.navy)),
            ),
        ]),
        const SizedBox(height: 10),
        Text(o.event.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.2)),
        const SizedBox(height: 6),
        Row(children: [
          const Icon(LucideIcons.clock, size: 15),
          const SizedBox(width: 6),
          Text('${hm(o.start)}–${hm(o.end)}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
          if (o.location != null && !moved) ...[
            const SizedBox(width: 14),
            const Icon(LucideIcons.mapPin, size: 15),
            const SizedBox(width: 4),
            Flexible(
              child: Text('${profile.place[0].toUpperCase()}${profile.place.substring(1)} ${o.location}',
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
            ),
          ],
        ]),
        if (moved) ...[
          const SizedBox(height: 8),
          ChangePair(before: o.event.location, after: o.location ?? '', note: 'theo thông báo mới', light: true),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration:
              BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
          child: Text(when, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// Thẻ "Bây giờ làm gì?": khoảng trống kế tiếp và việc nên làm trước.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.slot, required this.ranked, required this.overdue, required this.now, required this.k});
  final TimeRange? slot;
  final List<ScoredTask> ranked;
  final List<TaskItem> overdue;
  final DateTime now;
  final double k;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final s = slot;
    final pick = overdue.isNotEmpty ? overdue.first : (ranked.isEmpty ? null : ranked.first.task);
    final free = s == null
        ? 'Không còn khoảng trống trong 2 ngày tới'
        : (!s.start.isAfter(now.add(const Duration(minutes: 5)))
            ? 'Bạn đang rảnh tới ${hm(s.end)} · ${minutesText(s.duration.inMinutes)}'
            : 'Rảnh ${whenLabel(s.start, now).toLowerCase()}–${hm(s.end)}');
    return FlowCard(
      tone: Tone.suggest,
      onTap: () => pushScreen(context, const NowScreen()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Eyebrow('Bây giờ làm gì?', icon: LucideIcons.zap, tone: Tone.suggest),
        const SizedBox(height: 6),
        Text(free, style: context.text.titleMedium),
        const SizedBox(height: 10),
        if (pick == null)
          const Muted('Không có việc nào đang mở. Bấm + để thêm.')
        else
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(pick.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink)),
                  Muted('${overdue.isNotEmpty ? 'Quá hạn · ' : ''}khoảng ${estimateText(pick.estimateMin, k)}',
                      size: 12.5, maxLines: 1),
                ]),
              ),
              ToneButton(
                label: 'Bắt đầu',
                icon: LucideIcons.play,
                tone: Tone.suggest,
                small: true,
                onPressed: () => pushScreen(context, NowScreen(startTaskId: pick.id)),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({required this.code, this.from});
  final String code;
  final String? from;

  @override
  Widget build(BuildContext context) {
    final invite = AskProtocol.decodeInvite(code);
    if (invite == null) return const SizedBox.shrink();
    final who = (from == null || from!.isEmpty) ? 'Bạn cùng nhóm' : from!;
    final left = invite.expires.difference(DateTime.now());
    return FlowCard(
      tone: Tone.group,
      onTap: () => pushScreen(context, AskAnswerScreen(invite: invite, from: who)),
      child: Row(children: [
        LetterAvatar(who, tone: Tone.group, size: 40, solid: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$who hỏi: ${invite.title}', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            Muted(
                '${invite.slots.length} khung giờ${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn'}'
                ' · ${left.isNegative ? 'đã hết hạn' : 'hết hạn ${untilText(left.inMinutes).replaceFirst('còn ', 'sau ')}'}',
                size: 13),
          ]),
        ),
        const ToneChip('Trả lời', tone: Tone.group, solid: true),
      ]),
    );
  }
}

Future<void> _enableDeviceCalendar(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final svc = DeviceCalendarService();
  if (!await svc.ensurePermission()) {
    messenger.showSnackBar(const SnackBar(content: Text('Cần quyền Lịch. Mở Cài đặt điện thoại để cho phép.')));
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
          : 'Đang đọc giờ bận từ ${ids.length} lịch trên điện thoại')));
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday(
      {required this.profile,
      required this.onPickImage,
      required this.onQuickAdd,
      required this.onEnableDeviceCalendar});
  final Profile profile;
  final VoidCallback onPickImage;
  final VoidCallback onQuickAdd;
  final VoidCallback onEnableDeviceCalendar;

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      if (profile.id == 'office')
        ToneButton(label: profile.emptyAction, icon: LucideIcons.calendarCheck, onPressed: onEnableDeviceCalendar)
      else
        ToneButton(
            label: profile.emptyAction,
            icon: profile.usesShifts && !profile.usesPhoneCalendar ? LucideIcons.table : LucideIcons.imagePlus,
            onPressed: onPickImage),
      if (profile.id == 'learner_worker')
        OutlinedButton.icon(
            onPressed: onEnableDeviceCalendar,
            icon: const Icon(LucideIcons.smartphone, size: 18),
            label: const Text('Đọc lịch điện thoại')),
      TextButton.icon(
          onPressed: onQuickAdd, icon: const Icon(LucideIcons.keyboard, size: 18), label: const Text('Gõ nhanh')),
    ];
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: profile.icon,
          title: 'Bắt đầu với ${profile.defaultSource.toLowerCase()}',
          message: profile.emptyMessage,
          actions: actions,
        ),
      ),
    );
  }
}
