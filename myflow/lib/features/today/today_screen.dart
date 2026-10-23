import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/nudges.dart';
import '../../domain/scene_state.dart';
import '../../domain/week_load.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/ask_answer_screen.dart';
import '../groups/ask_create_screen.dart';
import '../groups/quick_ask_screen.dart';
import '../groups/reschedule_sheet.dart';
import '../groups/swap_screen.dart';
import '../memory/memory_actions.dart';
import '../memory/streak_sheet.dart';
import '../widgets/kind_style.dart';
import '../widgets/mascot.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';

/// Màn Hôm nay (màn 2): màn mở mỗi sáng. Một cột thẻ xếp theo việc cần chú ý trước:
/// xung đột → buổi kế tiếp (kèm đổi phòng) → mục vừa đọc từ ảnh → đếm ngược → nhắc rủ hội → khoảnh khắc
/// → lịch và hạn trong ngày → nhóm → tuần nhẹ hay nặng → streak → thay đổi mới.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // "còn 25 phút", "Đang diễn ra"… cập nhật mỗi phút.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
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
        if (data.events.isEmpty) {
          return _EmptyToday(
            onPickImage: () => pickAndCapture(context, ref),
            onQuickAdd: () => showQuickAddSheet(context, ref),
            onEnableDeviceCalendar: () => _enableDeviceCalendar(context, ref),
          );
        }
        return _TodayBody(data: data);
      },
    );
  }
}

class _TodayBody extends ConsumerWidget {
  const _TodayBody({required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = dateOnly(now);
    final upcoming = data.occurrences(now, addDays(today, 7)).where((o) => o.end.isAfter(now)).toList();

    // Kế tiếp: ưu tiên buổi học, ca làm, lịch thi; không có thì sự kiện gần nhất.
    Occurrence? firstOf(bool Function(Occurrence) test) {
      for (final o in upcoming) {
        if (!o.event.isPrivate && test(o)) return o;
      }
      return null;
    }

    const fixed = {EventKind.klass, EventKind.shift, EventKind.exam};
    final next = firstOf((o) => fixed.contains(o.event.kind)) ?? firstOf((o) => o.event.kind == EventKind.event);

    // Buổi hẹn nhóm bị đè đã có dòng "Xin dời" riêng, không báo trùng hai lần.
    bool teamMeeting(Occurrence o) => o.event.kind == EventKind.meeting && o.event.teamId != null;
    final overlaps = ConflictDetector().find(upcoming).where((c) => !teamMeeting(c.a) && !teamMeeting(c.b)).toList();
    final meetingClashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(today, 14)));

    final dayOcc = data.occurrences(today, addDays(today, 1))..sort((a, b) => a.start.compareTo(b.start));
    final flagged = {
      for (final c in ConflictDetector().find(dayOcc)) ...[c.a, c.b]
    };
    final soonDeadlines =
        data.deadlines(addDays(today, 1), addDays(today, 8)).where((o) => o.start.isAfter(now)).take(4).toList();

    final countdown = data.nextCountdown(now);
    final nudges = data.nudges(now);
    final moments = data.momentPrompts(now);
    final fromImage = _fromImage(data, upcoming.where((o) => !identical(o, next)).toList(), now);

    final meetings = upcoming.where((o) => o.event.kind == EventKind.meeting).take(2).toList();
    final changed = data.occurrences(today, addDays(today, 14)).where((o) => o.changed && o.end.isAfter(now)).toList();
    final cancels = data.exceptions
        .where((x) =>
            x.action == 'cancel' && !x.originalDate.isBefore(today) && x.originalDate.isBefore(addDays(today, 14)))
        .toList();

    // ---- Câu chào: tóm tắt một dòng ----
    final classes = dayOcc.where((o) => o.event.kind == EventKind.klass).length;
    final shifts = dayOcc.where((o) => o.event.kind == EventKind.shift).length;
    final dues = dayOcc.where((o) => o.event.isDeadline).length;
    final parts = <String>[
      if (classes > 0) '$classes buổi học',
      if (shifts > 0) '$shifts ca làm',
      if (dues > 0) '$dues hạn nộp',
      if (changed.length + cancels.length > 0) '${changed.length + cancels.length} thay đổi mới',
    ];
    final name = data.myName == 'Mình' ? '' : ' ${data.myName}';
    final greet = parts.isEmpty
        ? 'Chào bạn$name. Hôm nay không có lịch cố định.'
        : 'Chào bạn$name. Hôm nay có ${parts.join(', ')}.';

    final alerts = <Widget>[
      for (final c in overlaps.take(2)) _ConflictRow(c: c),
      for (final c in meetingClashes.take(1))
        _AlertRow(
          icon: LucideIcons.calendarSync,
          tone: Tone.alert,
          title: '${c.a.event.title} trùng ${c.b.event.title}',
          sub: '${whenLabel(c.a.start, now)}. Gửi mã xin dời, nhóm không thấy lý do.',
          action: 'Xin dời',
          onTap: () => showRescheduleSheet(context, c.a, data.myName),
        ),
    ];

    return FlowList(top: 2, children: [
      // 0. Khung cảnh tuần (N8): nhân vật của bạn diễn lại tuần; bấm để xem vì sao.
      if (data.sceneOn) ...[
        const _SceneHeader(),
        const SizedBox(height: 14),
      ],
      Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 14), child: Muted(greet, size: 14.5)),

      // 1. Xung đột (D2, H6)
      if (alerts.isNotEmpty)
        FlowCard(
          tone: Tone.alert,
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Eyebrow('Xung đột · chỉ cảnh báo, không tự xoá gì',
                  icon: LucideIcons.triangleAlert, tone: Tone.alert),
            ),
            ...alerts,
          ]),
        ),

      // 2. Buổi kế tiếp (D1)
      if (next != null) _NextHero(o: next, now: now),

      // 3. Mục vừa đọc từ ảnh (V2)
      if (fromImage != null) _FromImageCard(o: fromImage, now: now),

      // 4. Đếm ngược (N4)
      if (countdown != null) _CountdownCard(o: countdown, now: now),

      // 5. Nhắc rủ hội (N1)
      if (nudges.isNotEmpty) _NudgeCard(n: nudges.first),

      // 6. Khoảnh khắc sau buổi hẹn (N3)
      if (moments.isNotEmpty) _MomentPrompt(o: moments.first, now: now),

      // 7. Lịch hôm nay
      SectionHeader('Lịch hôm nay',
          count: dayOcc.isEmpty ? null : dayOcc.length,
          action: 'Mở lịch',
          onAction: () => ref.read(homeTabProvider.notifier).go(1)),
      if (dayOcc.isEmpty)
        const FlowCard(
          child: GhimSays(
            mood: GhimMood.happy,
            text: 'Hôm nay thong thả nha.',
            sub: 'Không có buổi nào. Hợp để hẹn bạn bè hoặc nghỉ một chút.',
            size: 46,
          ),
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

      // 8. Hạn sắp tới
      if (soonDeadlines.isNotEmpty) ...[
        SectionHeader('Hạn trong 7 ngày', count: soonDeadlines.length),
        ListGroup(inset: 72, children: [
          for (final o in soonDeadlines)
            OccurrenceTile(
              o: o,
              now: now,
              showDate: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
        ]),
      ],

      // 9. Nhóm
      if (meetings.isNotEmpty || data.inboxInvites.isNotEmpty) ...[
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
                onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
              ),
          ]),
      ],

      // 10. Tuần nhẹ hay nặng (N5)
      const SizedBox(height: 18),
      _WeekLoadCard(load: data.weekLoad(now), now: now),

      // 11. Streak (N2)
      if (data.flag('streaks')) _StreakCard(data: data, now: now),

      // 12. Thay đổi mới (D1)
      if (changed.isNotEmpty || cancels.isNotEmpty) ...[
        const SectionHeader('Thay đổi mới'),
        ListGroup(inset: 64, children: [
          for (final o in changed.take(4))
            ListRow(
              lead: LeadIcon(o.extra ? LucideIcons.circlePlus : LucideIcons.mapPin, tone: Tone.suggest),
              title: o.extra
                  ? '${o.event.title}: học bù ${dayLabel(o.start, now).toLowerCase()}'
                  : (o.location != o.event.location
                      ? '${o.event.title} dời sang ${o.location}'
                      : '${o.event.title} đổi giờ ${hm(o.start)}'),
              subtitle: '${whenLabel(o.start, now)} · đã sửa đúng buổi',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
            ),
          for (final x in cancels.take(3))
            ListRow(
              lead: const LeadIcon(LucideIcons.calendarX, tone: Tone.suggest),
              title:
                  '${data.event(x.eventId)?.title ?? 'Buổi học'} nghỉ ${dayLabel(x.originalDate, now).toLowerCase()}',
              subtitle: 'Theo thông báo · đã bỏ buổi này',
              chevron: true,
              onTap: () => pushScreen(context, EventDetailScreen(eventId: x.eventId)),
            ),
        ]),
      ],
    ]);
  }

  /// Sự kiện đời sống vừa đọc từ ảnh hoặc tin (vé, giao hàng, hẹn khám, thiệp) trong 7 ngày tới.
  static Occurrence? _fromImage(AppData data, List<Occurrence> upcoming, DateTime now) {
    for (final o in upcoming) {
      if (o.event.kind == EventKind.event && o.event.sourceId != null && !o.event.isPrivate) return o;
    }
    return null;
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
          LeadIcon(icon, tone: tone, size: 34, background: p.surface),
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
          '${hm(second.start)}–${hm(second.end)}. Bạn quyết định dời bên nào.',
      action: shift != null ? 'Nhờ thay ca' : null,
      onTap: shift != null
          ? () => pushScreen(context, SwapScreen(shiftEventId: shift.event.id, shiftStart: shift.start))
          : () => pushScreen(context, EventDetailScreen(eventId: first.event.id, focus: first.start)),
    );
  }
}

/// Thẻ nổi bật "Kế tiếp": buổi học, ca làm, lịch thi hoặc sự kiện gần nhất, kèm phòng mới nếu vừa đổi.
class _NextHero extends StatelessWidget {
  const _NextHero({required this.o, required this.now});
  final Occurrence o;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final kind = o.event.kind;
    final inMin = o.start.difference(now).inMinutes;
    final live = inMin <= 0;
    final moved = o.changed && !o.extra && (o.location ?? '') != (o.event.location ?? '');
    final label = switch (kind) {
      EventKind.shift => 'Ca kế tiếp',
      EventKind.klass => 'Lớp kế tiếp',
      EventKind.exam => 'Lịch thi',
      _ => 'Kế tiếp',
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
              child: Text(o.location!,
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

/// V2: vé, giao hàng, hẹn khám, thiệp vừa đọc từ ảnh. Nếu tin đổi ngày, lịch tự sửa.
class _FromImageCard extends ConsumerWidget {
  const _FromImageCard({required this.o, required this.now});
  final Occurrence o;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FlowCard(
      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(
          '${eventKindLabel(o.event.kind)} · ${dayLabel(o.start, now).toLowerCase()}',
          icon: LucideIcons.calendarHeart,
          tone: Tone.event,
          trailing: const ToneChip('Từ ảnh', icon: LucideIcons.sparkles, tone: Tone.suggest),
        ),
        const SizedBox(height: 6),
        Text('${o.event.title} · ${hm(o.start)}–${hm(o.end)}', style: context.text.titleMedium),
        const SizedBox(height: 2),
        Muted(
            '${o.location == null ? '' : '${o.location} · '}Đọc từ ảnh bạn đã chia sẻ. Có tin đổi ngày thì lịch tự sửa.',
            size: 13),
      ]),
    );
  }
}

/// N4: đếm ngược ngày quan trọng (thi, sinh nhật, kỷ niệm, vé).
class _CountdownCard extends StatelessWidget {
  const _CountdownCard({required this.o, required this.now});
  final Occurrence o;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final tone = kindTone(o.event.kind);
    return FlowCard(
      onTap: () => pushScreen(context, EventDetailScreen(eventId: o.event.id, focus: o.start)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('${o.event.kind == EventKind.exam ? 'Lịch thi' : 'Ngày quan trọng'} · đếm ngược',
            icon: LucideIcons.timer, tone: tone == Tone.deadline ? Tone.deadline : tone),
        const SizedBox(height: 4),
        Text('${o.event.title}${o.location == null ? '' : ' · ${o.location}'}', style: context.text.titleMedium),
        Muted('${weekdayName(o.start)}, ${dmy(o.start)} · ${hm(o.start)}', size: 13),
        const SizedBox(height: 10),
        Countdown(target: o.start),
      ]),
    );
  }
}

/// N1: "Hội mình lâu chưa gặp". Tối đa 1 nhắc mỗi nhóm mỗi tuần, tắt được.
class _NudgeCard extends ConsumerWidget {
  const _NudgeCard({required this.n});
  final GroupNudge n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FlowCard(
      tone: Tone.group,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GhimSays(
          mood: GhimMood.wink,
          text: '${n.team.name} đã ${n.gapDays} ngày chưa gặp',
          sub: 'Lâu rồi hội mình chưa gặp. Hỏi giờ không? Không ai phải gửi lịch cho ai.',
          trailing: PopupMenuButton<String>(
            tooltip: 'Tuỳ chọn nhắc',
            icon: const Icon(LucideIcons.ellipsisVertical, size: 18),
            onSelected: (v) {
              if (v == 'off') {
                turnOffNudge(ref, n.team.id);
                showFlowSnack(context, 'Đã tắt nhắc rủ ${n.team.name}. Bật lại trong Cài đặt.');
              }
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'off', child: Text('Tắt nhắc nhóm này'))],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          ToneButton(
            label: 'Hỏi giờ',
            icon: LucideIcons.calendarPlus,
            tone: Tone.group,
            small: true,
            onPressed: () => pushScreen(context, AskCreateScreen(teamId: n.team.id, title: 'Hội mình gặp nhau')),
          ),
          ToneButton(
            label: 'Hỏi nhanh',
            icon: LucideIcons.zap,
            tone: Tone.group,
            soft: true,
            small: true,
            onPressed: () => pushScreen(context, QuickAskScreen(teamId: n.team.id)),
          ),
          TextButton(onPressed: () => snoozeNudge(ref, n.team.id), child: const Text('Để tuần sau')),
        ]),
      ]),
    );
  }
}

/// N3: sau buổi hẹn, hỏi "Hôm đó thế nào?".
class _MomentPrompt extends ConsumerWidget {
  const _MomentPrompt({required this.o, required this.now});
  final Occurrence o;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    Widget chip(IconData icon, String label, VoidCallback onTap) => ActionChip(
          avatar: Icon(icon, size: 16, color: p.strong(Tone.suggest)),
          label: Text(label),
          onPressed: onTap,
        );
    return FlowCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GhimSays(
          mood: GhimMood.happy,
          size: 46,
          text: '${o.event.title} ${dayLabel(o.start, now).toLowerCase()}. Hôm đó thế nào?',
          sub: 'Một tấm ảnh hoặc một cảm xúc, gắn vào tường ảnh tháng.',
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          chip(LucideIcons.camera, 'Chụp một tấm', () async {
            if (await pickMomentPhoto(context, ref, o: o) && context.mounted) {
              showFlowSnack(context, 'Đã thêm ảnh vào tường ảnh ngày ${dm(o.start)}');
            }
          }),
          chip(LucideIcons.smile, 'Chọn cảm xúc', () => showMomentSheet(context, ref, o: o)),
          chip(LucideIcons.x, 'Bỏ qua', () => skipMoment(ref, o)),
        ]),
      ]),
    );
  }
}

/// N5: tuần nhẹ hay nặng, gợi ý ngày rảnh nhất để hẹn.
class _WeekLoadCard extends ConsumerWidget {
  const _WeekLoadCard({required this.load, required this.now});
  final WeekLoad load;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final lightest = load.lightest(from: now);
    final heaviest = load.heaviest;
    final tone = load.heavy ? Tone.deadline : (load.level == 'nhẹ' ? Tone.group : Tone.klass);
    final title = switch (load.level) {
      'nặng' => 'Tuần này khá nặng',
      'nhẹ' => 'Tuần này nhẹ nhàng',
      _ => 'Tuần này vừa phải',
    };
    final freeH = heaviest.freeMin / 60;
    return FlowCard(
      onTap: () => ref.read(homeTabProvider.notifier).go(1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (load.heavy && MascotScope.of(context)) ...[
          GhimSays(
            mood: GhimMood.worry,
            size: 44,
            text:
                '${weekdayName(heaviest.day)} hơi chật, chỉ còn ${freeH < 1 ? '${heaviest.freeMin} phút' : '${freeH.toStringAsFixed(freeH % 1 == 0 ? 0 : 1).replaceAll('.', ',')} giờ'} trống.',
            sub: '${weekdayName(lightest.day)} rảnh nhất, hợp để hẹn.',
          ),
          const SizedBox(height: 12),
        ] else ...[
          Eyebrow(title, icon: LucideIcons.gauge, tone: tone),
          const SizedBox(height: 4),
          Text('${weekdayName(lightest.day)} rảnh nhất, hợp để hẹn.', style: context.text.titleSmall),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: 64,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in load.days)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(
                      height: 6 + 38 * d.load.clamp(0.0, 1.0),
                      decoration: BoxDecoration(
                        color: d.load > load.threshold
                            ? p.base(Tone.deadline)
                            : (sameDay(d.day, lightest.day) ? p.base(Tone.group) : p.soft(Tone.klass)),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(shortWeekday(d.day),
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: sameDay(d.day, now) ? FontWeight.w800 : FontWeight.w600,
                            color: sameDay(d.day, now) ? p.strong(Tone.klass) : p.ink3)),
                  ]),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Muted('Bận ${(load.average * 100).round()}% giờ thức (7h–22h) · cam là ngày kín trên 60%', size: 12.5),
      ]),
    );
  }
}

/// N2: hai streak tự tính.
class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.data, required this.now});
  final AppData data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final inbox = data.inboxStreak(now);
    Team? bestTeam;
    var bestN = -1;
    for (final t in data.teams) {
      final s = data.meetStreak(t, now).current;
      if (s > bestN) {
        bestN = s;
        bestTeam = t;
      }
    }
    final meet = bestTeam == null ? null : data.meetStreak(bestTeam, now);
    return FlowCard(
      onTap: () => showStreakSheet(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (inbox.brokeLast) ...[
          GhimSays(
            mood: GhimMood.cheer,
            size: 44,
            text: 'Chuỗi nghỉ một nhịp, kỷ lục ${inbox.best} tuần vẫn còn đó.',
            sub: 'Tuần này đạt 5 ngày là bắt đầu lại.',
          ),
          const SizedBox(height: 12),
        ],
        Row(children: [
          FlameIcon(data.inboxFlame(now), size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hộp duyệt sạch · ${inbox.current} tuần',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
              Muted(
                  'Kỷ lục ${inbox.best}${inbox.freezes > 0 ? ' · còn ${inbox.freezes} lượt nghỉ miễn đứt' : ''}'
                  '${inbox.current > 0 ? ' · còn ${Flames.nextMilestone(inbox.current, monthly: false) - inbox.current} tuần tới mốc' : ''}',
                  size: 12.5),
            ]),
          ),
          TextButton(onPressed: () => showStreakSheet(context), child: const Text('Xem mốc')),
        ]),
        if (meet != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            FlameIcon(data.meetFlame(bestTeam!, now), size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Lửa hội · ${bestTeam.name} ${meet.current} tháng',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: p.ink)),
                Muted(
                    meet.currentDone
                        ? 'Tháng này đã gặp'
                        : 'Còn ${Flames.daysLeft(now, monthly: true)} ngày hết tháng mà chưa gặp',
                    size: 12.5),
              ]),
            ),
            if (!meet.currentDone && Flames.daysLeft(now, monthly: true) <= 2)
              Icon(LucideIcons.hourglass, size: 18, color: p.ink3),
          ]),
        ],
        const SizedBox(height: 8),
        const Muted('Nhận hay bỏ mục đều tính như nhau. Bấm để xem luật và đánh dấu kỳ nghỉ.', size: 12.5),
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
            Text('$who hỏi giờ: ${invite.title}',
                style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            Muted(
                '${invite.slots.length} khung${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn kèo'}'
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

/// Khung cảnh tuần ở đầu màn Hôm nay. Tính lại mỗi khi dữ liệu đổi và mỗi phút (giờ trong ngày đổi cảnh Đêm).
class _SceneHeader extends ConsumerWidget {
  const _SceneHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appDataProvider).value;
    final until = ref.watch(celebrateProvider);
    if (data == null) return const SizedBox.shrink();
    final now = DateTime.now();
    var scene = data.scene(now);
    if (until != null && now.isBefore(until)) {
      scene = SceneResult(
          mood: SceneMood.celebrate, bg: scene.bg, why: scene.why, say: 'Xếp xong hết rồi!', trip: scene.trip);
      Future.delayed(until.difference(now), () {
        if (context.mounted) ref.read(celebrateProvider.notifier).clear();
      });
    }
    if (!MascotScope.of(context)) {
      scene = SceneResult(mood: scene.mood, bg: scene.bg, dream: scene.dream, why: scene.why, say: '');
    }
    final inbox = data.inboxStreak(now);
    return SceneCard(
      scene: scene,
      species: data.avatarSpecies,
      color: data.avatarColor,
      flame: data.flag('streaks') ? data.inboxFlame(now) : null,
      flameCount: inbox.current == 0 ? null : inbox.current,
      onTap: () => showSceneWhySheet(context),
    );
  }
}

/// Trạng thái trống: chưa có gì trong lịch.
class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.onPickImage, required this.onQuickAdd, required this.onEnableDeviceCalendar});
  final VoidCallback onPickImage;
  final VoidCallback onQuickAdd;
  final VoidCallback onEnableDeviceCalendar;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (MascotScope.of(context))
            const Ghim(mood: GhimMood.happy, size: 96)
          else
            const LeadIcon(LucideIcons.camera, tone: Tone.klass, size: 76),
          const SizedBox(height: 16),
          Text('Hôm nay thong thả nha.', style: context.text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              'Lịch còn trống. Chia sẻ một ảnh thời khoá biểu, bảng ca hay vé, MyFlow xếp vào lịch giúp bạn.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: flowBodyFont, fontSize: 14.5, color: p.ink2, height: 1.45),
            ),
          ),
          const SizedBox(height: 20),
          ToneButton(label: 'Chia sẻ ảnh lịch đầu tiên', icon: LucideIcons.imagePlus, onPressed: onPickImage),
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
            TextButton.icon(
                onPressed: onQuickAdd, icon: const Icon(LucideIcons.keyboard, size: 18), label: const Text('Gõ nhanh')),
            TextButton.icon(
                onPressed: onEnableDeviceCalendar,
                icon: const Icon(LucideIcons.smartphone, size: 18),
                label: const Text('Đọc lịch điện thoại')),
          ]),
        ]),
      ),
    );
  }
}
