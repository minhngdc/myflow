import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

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
import '../groups/ask_answer_screen.dart';
import '../groups/reschedule_sheet.dart';
import '../groups/swap_screen.dart';
import '../groups/team_detail_screen.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../review/review_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
<<<<<<< Updated upstream
=======
import 'scene_card.dart';
import 'package:google_fonts/google_fonts.dart';
>>>>>>> Stashed changes

/// Màn Hôm nay (F1): gom việc cần chú ý trước vào một cột thẻ.
/// Thứ tự: xung đột → lớp/ca kế tiếp → kịp di chuyển → Bây giờ làm gì → đếm ngược thi → hạn → nhóm → quá tải → thay đổi.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            onEnableDeviceCalendar: () => _enableDeviceCalendar(context, ref),
          );
        }
        return _TodayBody(data: data, profile: profile);
      },
    );
  }
}

class _TodayBody extends ConsumerWidget {
  const _TodayBody({required this.data, required this.profile});
  final AppData data;
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final now = DateTime.now();
    final today = dateOnly(now);
    final week = data.occurrences(today, addDays(today, 7));
    final upcoming = week.where((o) => o.end.isAfter(now)).toList();
    final todayOcc = upcoming.where((o) => sameDay(o.start, now)).toList();

    Occurrence? firstOf(bool Function(Occurrence) test) {
      for (final o in upcoming) {
        if (test(o)) return o;
      }
      return null;
    }

    final sessionKinds = profile.usesShifts && !profile.usesPhoneCalendar
        ? {EventKind.shift}
        : {EventKind.klass, if (profile.usesShifts) EventKind.shift};
    final next = firstOf((o) => sessionKinds.contains(o.event.kind) && !o.event.isPrivate) ??
        firstOf((o) => !o.event.isPrivate && o.event.kind != EventKind.meeting);
    final nextShift = profile.usesShifts ? firstOf((o) => o.event.kind == EventKind.shift) : null;

    final detector = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes);
    final conflicts = detector.find(upcoming);
    final overlaps = conflicts
        .where(
            (c) => c.reason == 'overlap' && c.a.event.kind != EventKind.meeting && c.b.event.kind != EventKind.meeting)
        .toList();
    final travel = conflicts.where((c) => c.reason == 'travel').toList();
    final meetingClashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(today, 14)));

    final mine = data.myTasks;
    final open = mine.where((t) => !t.done && t.due != null).toList()..sort((a, b) => a.due!.compareTo(b.due!));
    final soon = open.where((t) => t.due!.isBefore(addDays(now, 7))).take(3).toList();

    final busy = data.occurrences(now, now.add(const Duration(days: 14))).map((o) => o.range).toList();
    final planner = Planner();
    final checks = planner.edf(mine, busy, now, k: data.kFactor);
    final overloaded = checks.where((c) => c.overloaded).toList();
    final slots = planner.freeSlots(busy, now, addDays(today, 2));
    final slot = slots.isEmpty ? null : slots.first;
    final ranked = slot == null ? <ScoredTask>[] : planner.nowWhat(mine, slot, now, k: data.kFactor);
    final overdue = mine.where((t) => !t.done && t.due != null && t.due!.isBefore(now)).toList();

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
    final pendingChanges = data.pending.where((x) => x.kind == 'change').toList();
    final sessionsToday = todayOcc.where((o) => sessionKinds.contains(o.event.kind)).length;

<<<<<<< Updated upstream
    final greeting = StringBuffer('Chào ${data.myName}. ');
    greeting.write(
        sessionsToday == 0 ? 'Hôm nay không có ${profile.session}' : 'Hôm nay có $sessionsToday ${profile.session}');
    final news = changed.length + cancels.length;
    if (news > 0) greeting.write(', $news thay đổi mới');
    if (data.pending.isNotEmpty) greeting.write(' và ${data.pending.length} mục chờ duyệt');
    greeting.write('.');

    return FlowList(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
        child: Muted(greeting.toString(), size: 13.5),
=======
    final alerts = <Widget>[
      if (data.pending.isNotEmpty)
        _AlertRow(
          icon: AppIcons.inbox,
          tone: Tone.klass,
          title: '${data.pending.length} mục đọc từ ảnh đang chờ duyệt',
          sub: 'Không mục nào tự vào lịch khi chưa chắc chắn.',
          action: 'Duyệt',
          onTap: () => pushScreen(context, const ReviewScreen()),
        ),
      for (final c in overlaps.take(2))
        _AlertRow(
          icon: AppIcons.triangleAlert,
          tone: Tone.alert,
          title: '${c.a.event.title} trùng ${c.b.event.title}',
          sub: '${dayLabel(c.a.start, now)}: ${hm(c.a.start)}–${hm(c.a.end)} và ${hm(c.b.start)}–${hm(c.b.end)}. '
              'Chỉ cảnh báo, bạn quyết định dời bên nào.',
          onTap: () => pushScreen(context, EventDetailScreen(eventId: c.a.event.id, focus: c.a.start)),
        ),
      for (final c in meetingClashes.take(1))
        _AlertRow(
          icon: AppIcons.calendarSync,
          tone: Tone.alert,
          title: 'Buổi hẹn nhóm ${c.a.event.title} trùng ${c.b.event.title}',
          sub: '${whenLabel(c.a.start, now)}. Báo lại với nhóm qua kênh quen thuộc; app không tự huỷ hẹn.',
          onTap: () => pushScreen(context, EventDetailScreen(eventId: c.a.event.id, focus: c.a.start)),
        ),
      for (final g in gaps.take(1))
        _AlertRow(
          icon: AppIcons.timer,
          tone: Tone.deadline,
          title: 'Hai buổi cách nhau ${g.minutes} phút',
          sub: '${g.a.event.title} xong ${hm(g.a.end)}, ${g.b.event.title} bắt đầu ${hm(g.b.start)}. '
              'Khoảng đệm bạn chọn: ${data.gapMinutes} phút.',
          onTap: () => pushScreen(context, EventDetailScreen(eventId: g.b.event.id, focus: g.b.start)),
        ),
      for (final code in data.inboxInvites.take(1)) _InviteRow(code: code, from: data.settings['inbox_from']),
    ];

    final shownAlerts = alerts.take(3).toList();
    final dueToday = tasks.where((o) => o.dated && (sameDay(o.due, now) || o.due.isBefore(now))).length;
    final showScene = data.sceneOn && MascotScope.of(context);
    var k = 0;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(appDataProvider);
        await ref.read(appDataProvider.future);
      },
      child: FlowList(top: 2, children: [
        FadeSlideIn(
          index: k++,
          child: _Greeting(data: data, summary: todaySummary(upcomingToday.length, dueToday)),
        ),
        if (showScene) ...[
          FadeSlideIn(index: k++, child: SceneCard(data: data, celebrating: celebrating)),
          const SizedBox(height: 12),
        ],
        FadeSlideIn(
          index: k++,
          child: Row(children: [
            _QuickTile(
                icon: 'calendar',
                label: 'Sự kiện',
                onTap: () => showQuickCreate(context, ref, start: nextHalfHour(DateTime.now()))),
            const SizedBox(width: 8),
            _QuickTile(
                icon: 'tasks',
                label: 'Việc',
                onTap: () => showQuickCreate(context, ref, start: nextHalfHour(DateTime.now()), task: true)),
            const SizedBox(width: 8),
            _QuickTile(icon: 'voice', label: 'Nói', onTap: () => showQuickAddSheet(context, ref, voice: true)),
            const SizedBox(width: 8),
            _QuickTile(icon: 'ocr', label: 'Ảnh', onTap: () => showCaptureSheet(context, ref)),
          ]),
        ),
        const SizedBox(height: 20),

        if (shownAlerts.isNotEmpty)
          FadeSlideIn(
            index: k++,
            child: FlowCard(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, 12, 2),
                  child: Eyebrow('Cần xem', icon: AppIcons.bellDot, tone: Tone.alert),
                ),
                ...shownAlerts,
              ]),
            ),
          ),

        // ---- Sắp tới ----
        PageSection(upcomingToday.isEmpty ? 'Sắp tới' : 'Còn lại hôm nay',
            count: upcomingToday.isEmpty ? null : upcomingToday.length,
            action: 'Xem lịch',
            onAction: () => ref.read(homeTabProvider.notifier).go(Tabs.calendar),
            first: shownAlerts.isEmpty),
        if (upcomingToday.isNotEmpty)
          ListGroup(inset: 72, children: [
            for (final o in upcomingToday.take(4))
              OccurrenceTile(
                o: o,
                now: now,
                onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
              ),
          ])
        else if (next != null)
          ListGroup(inset: 72, children: [
            OccurrenceTile(
              o: next,
              now: now,
              showDate: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: next.event.id, focus: next.start)),
            ),
          ])
        else
          FlowCard(
            child: Row(children: [
              if (MascotScope.of(context)) ...[const KitSticker(Sticker.noData, size: 64), const SizedBox(width: 10)],
              const Expanded(child: Muted('Chưa có lịch nào sắp tới. Tạo bằng chữ, giọng nói hoặc ảnh.')),
              TextButton(onPressed: () => showCreateMenu(context, ref), child: const Text('Tạo')),
            ]),
          ),

        // ---- Việc cần nhớ (tối đa 2) ----
        PageSection('Việc cần nhớ',
            count: tasks.isEmpty ? null : tasks.length,
            action: overdue > 0 ? '$overdue quá hạn' : 'Tất cả',
            onAction: () => ref.read(homeTabProvider.notifier).go(Tabs.tasks)),
        if (tasks.isEmpty)
          FlowCard(
            child: Row(children: [
              if (MascotScope.of(context)) ...[const KitSticker(Sticker.taskDone, size: 64), const SizedBox(width: 10)],
              const Expanded(child: Muted('Không còn việc nào đang chờ.')),
              TextButton(
                onPressed: () =>
                    showQuickCreate(context, ref, start: DateTime(now.year, now.month, now.day, 18), task: true),
                child: const Text('Thêm việc'),
              ),
            ]),
          )
        else
          ListGroup(
              inset: 52,
              children: [for (final o in tasks.take(3)) TaskTile(key: ValueKey(o.task.id + o.key), occ: o, now: now)]),

        // ---- Đếm ngược (tối đa 2) ----
        if (countdowns.isNotEmpty) ...[
          PageSection('Đếm ngược', action: 'Túi sự kiện', onAction: () => pushScreen(context, const PocketScreen())),
          SizedBox(
            height: 150,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: i < countdowns.length
                      ? CountdownCard(item: countdowns[i], cover: data.eventCover(countdowns[i].event.id), now: now)
                      : const SizedBox(),
                ),
              ],
            ]),
          ),
        ],

        // ---- Thay đổi mới (D1) ----
        if (changed.isNotEmpty || cancels.isNotEmpty) ...[
          const PageSection('Thay đổi mới'),
          ListGroup(inset: 64, children: [
            for (final o in changed.take(3))
              ListRow(
                lead: LeadIcon(o.extra ? AppIcons.circlePlus : AppIcons.mapPin, tone: Tone.suggest),
                title: o.extra
                    ? '${o.event.title}: buổi bù ${dayLabel(o.start, now).toLowerCase()}'
                    : (o.location != o.event.location
                        ? '${o.event.title} dời sang ${o.location}'
                        : '${o.event.title} đổi giờ ${hm(o.start)}'),
                subtitle: '${whenLabel(o.start, now)} · đã sửa đúng buổi',
                chevron: true,
                onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
              ),
            for (final x in cancels.take(2))
              ListRow(
                lead: const LeadIcon(AppIcons.calendarX, tone: Tone.suggest),
                title: '${data.event(x.eventId)?.title ?? 'Buổi'} nghỉ ${dayLabel(x.originalDate, now).toLowerCase()}',
                subtitle: 'Theo thông báo · đã bỏ buổi này',
                chevron: true,
                onTap: () => pushScreen(context, EventDetailScreen(eventId: x.eventId)),
              ),
          ]),
        ],

        const SizedBox(height: 24),
        FlowCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          onTap: () => ref.read(homeTabProvider.notifier).go(Tabs.groups),
          child: Row(children: [
            const KitIcon('groups', size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tìm giờ rảnh chung với nhóm',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.flow.ink)),
                const Muted('Mỗi người chỉ chia sẻ giờ bận/rảnh đã đồng ý', size: 12.5),
              ]),
            ),
            Icon(AppIcons.arrowRight, size: 18, color: context.flow.ink3),
          ]),
        ),
        if (data.events.isEmpty && data.tasks.isEmpty)
          Center(
            child: TextButton.icon(
              onPressed: () => _enableDeviceCalendar(context, ref),
              icon: const Icon(AppIcons.smartphone, size: 18),
              label: const Text('Đọc giờ bận từ lịch điện thoại'),
            ),
          ),
      ]),
    );
  }
}

/// "2 sự kiện còn lại · 1 việc đến hạn".
String todaySummary(int events, int tasks) {
  if (events == 0 && tasks == 0) return 'Không còn lịch nào hôm nay';
  return [if (events > 0) '$events sự kiện còn lại', if (tasks > 0) '$tasks việc đến hạn'].join(' · ');
}

/// Lời chào đầu Hôm nay: thứ ngày, câu chào theo buổi và tóm tắt ngắn; icon ngày/đêm minh hoạ.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.data, required this.summary});
  final AppData data;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    final name = data.myName == 'Mình' ? '' : ', ${data.myName}';
    final h = now.hour;
    final night = h >= 18 || h < 5;
    final hello = h < 5
        ? 'Khuya rồi'
        : (h < 11 ? 'Chào buổi sáng' : (h < 14 ? 'Chào buổi trưa' : (h < 18 ? 'Chào buổi chiều' : 'Chào buổi tối')));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 0, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${weekdayName(now)}, ${dmy(now)}'.toUpperCase(),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: p.ink3)),
            const SizedBox(height: 4),
            Text('$hello$name.',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.7, color: p.ink)),
            const SizedBox(height: 2),
            Text(summary, style: GoogleFonts.quicksand(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink2)),
          ]),
        ),
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: (night ? Brand.blue : Brand.yellow).withValues(alpha: 0.22),
            shape: BoxShape.circle,
          ),
          child: Icon(night ? AppIcons.cloudMoon : AppIcons.cloudSun,
              size: 24, color: night ? Brand.blueDeep : const Color(0xFFF2A900)),
        ),
      ]),
    );
  }
}

/// Lối tạo nhanh: icon minh hoạ và nhãn ngắn.
class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Expanded(
      child: DecoratedBox(
        decoration: const BoxDecoration(),
        child: Material(
          color: p.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: p.cardBorder),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                KitIcon(icon, size: 28),
                const SizedBox(height: 3),
                Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink2)),
              ]),
            ),
          ),
        ),
>>>>>>> Stashed changes
      ),

      // ---- Xung đột (B2) ----
      for (final c in overlaps.take(2)) _ConflictCard(c: c),

      // ---- Lớp / ca kế tiếp ----
      if (next != null) _NextCard(o: next, profile: profile, now: now),
      if (nextShift != null && next != null && !(nextShift.event.id == next.event.id && nextShift.start == next.start))
        _NextCard(o: nextShift, profile: Profile.shiftWorker, now: now),

      // ---- Kịp di chuyển (B4) ----
      for (final c in travel.take(1))
        FlowCard(
          tone: Tone.deadline,
          onTap: () => pushScreen(context, EventDetailScreen(eventId: c.b.event.id, focus: c.b.start)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.footprints, color: p.strong(Tone.deadline)),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.ink), children: [
                const TextSpan(text: 'Có thể không kịp di chuyển. ', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(
                    text: '${c.a.event.title} kết thúc ${hm(c.a.end)} ở ${c.a.location}, ${c.b.event.title} bắt đầu '
                        '${hm(c.b.start)} ở ${c.b.location}. Cần ${c.needMin} phút đi lại cộng 10 phút đệm.'),
              ])),
            ),
          ]),
        ),

      // ---- Bây giờ làm gì? (E1) ----
      FlowCard(
        tone: Tone.suggest,
        onTap: () => pushScreen(context, const NowScreen()),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Eyebrow('Bây giờ làm gì?', icon: LucideIcons.zap, tone: Tone.suggest),
          const SizedBox(height: 6),
          Text(
            slot == null
                ? 'Không còn khoảng trống trong giờ thức'
                : 'Khoảng trống ${sameDay(slot.start, now) ? '' : '${weekdayName(slot.start)} '}${hm(slot.start)}–${hm(slot.end)} · ${minutesText(slot.duration.inMinutes)}',
            style: context.text.titleMedium,
          ),
          const SizedBox(height: 2),
          Muted(_nowHint(overdue, ranked, data.kFactor)),
          const SizedBox(height: 10),
          ToneButton(
            label: 'Xem 3 việc vừa khít',
            tone: Tone.suggest,
            small: true,
            onPressed: () => pushScreen(context, const NowScreen()),
          ),
<<<<<<< Updated upstream
=======
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child:
                  Text(action!, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.strong(tone))),
            )
          else
            Padding(
                padding: const EdgeInsets.only(top: 6), child: Icon(AppIcons.chevronRight, size: 18, color: p.ink3)),
>>>>>>> Stashed changes
        ]),
      ),

      // ---- Đếm ngược thi (A2) ----
      if (exam != null)
        FlowCard(
          onTap: () => pushScreen(context, EventDetailScreen(eventId: exam!.event.id, focus: exam.start)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Lịch thi · đếm ngược', icon: LucideIcons.squarePen, tone: Tone.deadline),
            const SizedBox(height: 4),
            Text('${exam.event.title}${exam.location == null ? '' : ' · ${exam.location}'}',
                style: context.text.titleMedium),
            Muted('${weekdayName(exam.start)} ${dm(exam.start)} · ${hm(exam.start)}–${hm(exam.end)}'),
            const SizedBox(height: 10),
            Countdown(target: exam.start),
          ]),
        ),

      // ---- Hạn gần nhất ----
      if (soon.isNotEmpty) ...[
        SectionHeader('Hạn gần nhất', action: 'Tất cả', onAction: () => ref.read(homeTabProvider.notifier).go(3)),
        ListGroup(children: [
          for (final t in soon) _TaskRow(t: t, now: now, k: data.kFactor, data: data),
        ]),
      ],

      // ---- Nhóm ----
      if (meetings.isNotEmpty || meetingClashes.isNotEmpty || data.inboxInvites.isNotEmpty) const SectionHeader('Nhóm'),
      for (final c in meetingClashes.take(1))
        FlowCard(
          tone: Tone.alert,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Buổi hẹn tự kiểm lại · C8', icon: LucideIcons.calendarSync, tone: Tone.alert),
            const SizedBox(height: 6),
            Text(
                '${c.a.event.title} ${weekdayName(c.a.start)} ${dm(c.a.start)}, ${hm(c.a.start)} trùng ${c.b.event.title}',
                style: context.text.titleMedium),
            const Muted('Nhóm sẽ không thấy lý do. Chỉ gửi mã “xin dời”.'),
            const SizedBox(height: 10),
            ToneButton(
              label: 'Gửi mã xin dời',
              icon: LucideIcons.send,
              tone: Tone.alert,
              small: true,
              onPressed: () => showRescheduleSheet(context, c.a, data.myName),
            ),
          ]),
        ),
      for (final code in data.inboxInvites.take(1)) _InboxCard(code: code, from: data.settings['inbox_from']),
      for (final o in meetings)
        FlowCard(
          tone: Tone.group,
          onTap: () {
            final t = o.event.teamId == null ? null : data.team(o.event.teamId!);
            if (t != null) pushScreen(context, TeamDetailScreen(teamId: t.id));
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Eyebrow(o.event.title,
                icon: LucideIcons.users, tone: Tone.group, trailing: const ToneChip('Đã chốt', tone: Tone.group)),
            const SizedBox(height: 4),
            Text(
                '${weekdayName(o.start)} ${dm(o.start)} · ${hm(o.start)}–${hm(o.end)}${o.location == null ? '' : ' · ${o.location}'}',
                style: context.text.titleMedium),
          ]),
        ),

      // ---- Tuần quá tải (E2) ----
      if (overloaded.isNotEmpty) _OverloadCard(c: overloaded.first),

      // ---- Thay đổi mới ----
      if (changed.isNotEmpty || cancels.isNotEmpty || pendingChanges.isNotEmpty) ...[
        const SectionHeader('Thay đổi mới'),
        ListGroup(children: [
          for (final o in changed.take(4))
            ListRow(
              lead: LeadIcon(o.extra ? LucideIcons.circlePlus : LucideIcons.mapPin, tone: Tone.suggest),
              title: o.extra
                  ? '${o.event.title}: học bù ${weekdayName(o.start)} ${dm(o.start)}'
                  : '${o.event.title} ${weekdayName(o.start)} ${dm(o.start)} ${o.location != o.event.location ? 'dời sang ${o.location}' : 'đổi giờ ${hm(o.start)}'}',
              subtitle: '${hm(o.start)}–${hm(o.end)} · đã sửa đúng buổi',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
          for (final x in cancels.take(3))
            ListRow(
              lead: const LeadIcon(LucideIcons.calendarX, tone: Tone.suggest),
              title: '${_titleOf(data, x.eventId)} ${weekdayName(x.originalDate)} ${dm(x.originalDate)} nghỉ',
              subtitle: 'Theo thông báo · đã bỏ buổi này',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: x.eventId)),
            ),
          for (final x in pendingChanges.take(2))
            ListRow(
              lead: const LeadIcon(LucideIcons.clock, tone: Tone.deadline),
              title: '${x.payload['event_title'] ?? 'Thông báo đổi lịch'}: ${_actionText(x.payload['action'])}',
              subtitle: 'Chờ bạn xác nhận trong hộp duyệt',
              chevron: true,
              onTap: () => pushScreen(context, const ReviewScreen()),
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

  static String _actionText(Object? a) => switch (a) { 'cancel' => 'nghỉ', 'extra' => 'học bù', _ => 'dời lịch' };

  static String _nowHint(List<TaskItem> overdue, List<ScoredTask> ranked, double k) {
    final parts = <String>[];
    if (overdue.isNotEmpty) {
      parts.add('${overdue.first.title} (${minutesText((overdue.first.estimateMin * k).round())}, quá hạn)');
    }
    for (final r in ranked.take(overdue.isEmpty ? 2 : 1)) {
      parts.add('${r.task.title}${r.fits ? '' : ' (khối 1)'}');
    }
    if (parts.isEmpty) return 'Không có việc nào đang mở. Gõ nhanh để thêm việc.';
    return 'Gợi ý đầu: ${parts.join(', rồi ')}.';
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.c});
  final Conflict c;

  @override
  Widget build(BuildContext context) {
    final shift = c.a.event.kind == EventKind.shift ? c.a : (c.b.event.kind == EventKind.shift ? c.b : null);
    final other = identical(shift, c.a) ? c.b : c.a;
    final first = shift == null ? c.a : other;
    final second = shift ?? c.b;
    return Consumer(builder: (context, ref, _) {
      return FlowCard(
        tone: Tone.alert,
        onTap: () {
          ref.read(homeTabProvider.notifier).go(1);
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow('Xung đột · ${weekdayName(c.a.start)} ${dm(c.a.start)}',
              icon: LucideIcons.triangleAlert, tone: Tone.alert),
          const SizedBox(height: 6),
          Text(
              '${first.event.title} ${hm(first.start)} trùng ${second.event.title} ${hm(second.start)}–${hm(second.end)}',
              style: context.text.titleMedium),
          const SizedBox(height: 2),
          const Muted('Chỉ cảnh báo, không tự xoá gì.'),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (shift != null)
              ToneButton(
                label: 'Nhờ đổi ca',
                icon: LucideIcons.arrowLeftRight,
                tone: Tone.alert,
                small: true,
                onPressed: () => pushScreen(context, SwapScreen(shiftEventId: shift.event.id, shiftStart: shift.start)),
              ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 36)),
              onPressed: () => ref.read(homeTabProvider.notifier).go(1),
              child: const Text('Xem lịch'),
            ),
          ]),
        ]),
      );
    });
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({required this.o, required this.profile, required this.now});
  final Occurrence o;
  final Profile profile;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final kind = o.event.kind;
    final tone = kindTone(kind);
    final label = switch (kind) {
      EventKind.shift => 'Ca kế tiếp',
      EventKind.klass => 'Lớp kế tiếp',
      EventKind.exam => 'Lịch thi',
      _ => 'Sắp tới',
    };
    final inMin = o.start.difference(now).inMinutes;
    final when = inMin <= 0
        ? 'đang diễn ra'
        : (inMin < 60 * 24 ? 'sau ${minutesText(inMin)}' : '${weekdayName(o.start)} ${dm(o.start)}');
    final moved = o.changed && !o.extra && (o.location ?? '') != (o.event.location ?? '');
    return FlowCard(
      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('$label · $when',
            icon: kindIcon(kind),
            tone: tone,
            trailing: o.changed
                ? ToneChip(o.extra ? 'Học bù' : (moved ? 'Đổi phòng' : 'Đổi giờ'),
                    icon: LucideIcons.sparkles, tone: Tone.suggest)
                : null),
        TitleL(o.event.title),
        Muted('${hm(o.start)}–${hm(o.end)}${o.location == null || moved ? '' : ' · ${o.location}'}'),
        if (moved) ...[
          const SizedBox(height: 8),
          ChangePair(before: o.event.location, after: o.location ?? '', note: 'theo thông báo mới'),
        ],
      ]),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.t, required this.now, required this.k, required this.data});
  final TaskItem t;
  final DateTime now;
  final double k;
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final due = t.due!;
    final overdue = due.isBefore(now);
    final left = due.difference(now);
    final chip = overdue
        ? const ToneChip('Quá hạn', tone: Tone.alert)
        : ToneChip(
            left.inHours < 24
                ? (sameDay(due, now) ? 'Hôm nay' : '${left.inHours} giờ')
                : '${(left.inHours / 24).ceil()} ngày',
            tone: Tone.deadline);
    final project = t.projectId == null ? null : data.project(t.projectId!);
    return ListRow(
      lead: LeadIcon(
          overdue ? LucideIcons.circleAlert : (project != null ? LucideIcons.presentation : LucideIcons.clipboardList),
          tone: overdue ? Tone.alert : Tone.deadline),
      title: t.title,
      subtitle: overdue
          ? 'Quá hạn ${spanText(now.difference(due).inMinutes.clamp(1, 1 << 30))} · ${minutesText((t.estimateMin * k).round())}'
          : '${weekdayName(due)} ${dm(due)}, ${hm(due)}${project != null ? ' · hạn nội bộ' : ''}',
      trailing: chip,
      onTap: () => pushScreen(context, const PlanScreen()),
    );
  }
}

class _OverloadCard extends StatelessWidget {
  const _OverloadCard({required this.c});
  final DeadlineCheck c;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    String h(int m) => (m / 60).toStringAsFixed(1).replaceAll('.', ',');
    return FlowCard(
      onTap: () => pushScreen(context, const PlanScreen()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('Tuần này quá tải',
            icon: LucideIcons.trendingUp,
            tone: Tone.alert,
            trailing: Text('Kế hoạch tuần',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.strong(Tone.klass)))),
        const SizedBox(height: 6),
        Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: p.ink), children: [
          const TextSpan(text: 'Thiếu '),
          TextSpan(text: '${h(c.deficitMin)} giờ', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: ' trước ${c.task.title} (${weekdayName(c.task.due!)} ${hm(c.task.due!)}).'),
        ])),
        const SizedBox(height: 8),
        FlowBar(value: 1, color: p.base(Tone.alert)),
        const SizedBox(height: 4),
        Row(children: [
          Muted('Cần ${h(c.requiredMin)} giờ', size: 12),
          const Spacer(),
          Muted('Trống ${h(c.availableMin)} giờ', size: 12),
        ]),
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
<<<<<<< Updated upstream
    final left = invite.expires.difference(DateTime.now());
    return FlowCard(
=======
    return _AlertRow(
      icon: AppIcons.calendarPlus,
>>>>>>> Stashed changes
      tone: Tone.group,
      onTap: () => pushScreen(context, AskAnswerScreen(invite: invite, from: who)),
      child: Row(children: [
        LetterAvatar(who, tone: Tone.group),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$who hỏi giờ: ${invite.title}', style: context.text.titleMedium),
            Muted(
                '${invite.slots.length} khung${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn kèo'}'
                ' · ${left.isNegative ? 'đã hết hạn' : 'hết hạn sau ${spanText(left.inMinutes)}'}'),
          ]),
        ),
        const Icon(LucideIcons.chevronRight),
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

<<<<<<< Updated upstream
class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.profile, required this.onPickImage, required this.onEnableDeviceCalendar});
  final Profile profile;
  final VoidCallback onPickImage;
  final VoidCallback onEnableDeviceCalendar;

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      if (profile.id == 'office')
        ToneButton(label: profile.emptyAction, icon: LucideIcons.calendarCheck, onPressed: onEnableDeviceCalendar)
      else
        ToneButton(
            label: profile.emptyAction,
            icon: profile.usesShifts && !profile.usesPhoneCalendar
                ? LucideIcons.table
                : LucideIcons.imagePlus,
            onPressed: onPickImage),
      if (profile.id == 'learner_worker')
        OutlinedButton.icon(
            onPressed: onPickImage, icon: const Icon(LucideIcons.briefcase), label: const Text('Chọn ảnh bảng ca')),
      if (profile.id == 'learner_worker')
        OutlinedButton.icon(
            onPressed: onEnableDeviceCalendar,
            icon: const Icon(LucideIcons.calendar),
            label: const Text('Bật đọc lịch điện thoại')),
    ];
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: profile.icon,
          tone: Tone.klass,
          title: 'Bắt đầu với ${profile.defaultSource.toLowerCase()}',
          message: profile.emptyMessage,
          actions: actions,
        ),
      ),
=======
/// Tiêu đề mục dùng chung cho Hôm nay và Nhóm: đủ lớn để chia nhóm rõ, nhãn hành động nhỏ hơn và nhạt hơn.
class PageSection extends StatelessWidget {
  const PageSection(this.text, {super.key, this.action, this.onAction, this.first = false, this.count});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final bool first;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Padding(
      padding: EdgeInsets.fromLTRB(4, first ? 4 : 26, 2, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.3)),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              Text('$count', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink3)),
            ],
          ]),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(action!,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.strong(Tone.klass))),
            ),
          ),
      ]),
>>>>>>> Stashed changes
    );
  }
}
