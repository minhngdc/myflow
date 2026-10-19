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
import '../groups/ask_answer_screen.dart';
import '../groups/reschedule_sheet.dart';
import '../groups/swap_screen.dart';
import '../groups/team_detail_screen.dart';
import '../now/now_screen.dart';
import '../plan/plan_screen.dart';
import '../review/review_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';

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
    final left = invite.expires.difference(DateTime.now());
    return FlowCard(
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
    );
  }
}
