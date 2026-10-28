import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../calendar/quick_create.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../groups/ask_answer_screen.dart';
import '../pocket/pocket_screen.dart';
import '../review/review_screen.dart';
import '../tasks/task_widgets.dart';
import '../widgets/mascot.dart';
import '../widgets/occurrence_tile.dart';
import '../widgets/ui.dart';
import 'scene_card.dart';
import 'package:google_fonts/google_fonts.dart';

/// Hôm nay (V15 mục 2): lời chào → khung cảnh tuần N8 → lối tạo nhanh → điều cần xem (chờ duyệt, trùng giờ, sát giờ,
/// lời hỏi nhóm) → sắp tới → việc quan trọng → tối đa 2 đếm ngược → thay đổi mới. Không nhồi thống kê, streak hay
/// thẻ lan man.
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
      data: (data) => _TodayBody(data: data),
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
    final dayOcc = data.occurrences(today, addDays(today, 1))..sort((a, b) => a.start.compareTo(b.start));
    final upcomingToday = dayOcc.where((o) => o.end.isAfter(now)).toList();
    final week = data.occurrences(now, addDays(today, 7));
    final next = upcomingToday.isNotEmpty ? null : week.where((o) => o.start.isAfter(now)).firstOrNull;

    // ---- Điều cần xem ----
    bool teamMeeting(Occurrence o) => o.event.kind == EventKind.meeting && o.event.teamId != null;
    final overlaps = ConflictDetector()
        .find(week)
        .where((c) => c.b.end.isAfter(now) && !teamMeeting(c.a) && !teamMeeting(c.b))
        .toList();
    final meetingClashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(today, 14)));
    final gaps = ConflictDetector.gaps(upcomingToday, data.gapMinutes);
    final tasks = data.openTasks(now);
    final overdue = tasks.where((o) => o.due.isBefore(now)).length;
    final countdowns = data.countdowns(now).where((c) => !c.passed).take(2).toList();
    final changed = data.occurrences(today, addDays(today, 14)).where((o) => o.changed && o.end.isAfter(now)).toList();
    final cancels = data.exceptions
        .where((x) =>
            x.action == 'cancel' &&
            x.sourceId != null &&
            !x.originalDate.isBefore(today) &&
            x.originalDate.isBefore(addDays(today, 14)))
        .toList();
    final celebrating = ref.watch(celebrateProvider) != null;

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
      ),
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
                padding: const EdgeInsets.only(top: 6), child: Icon(AppIcons.chevronRight, size: 18, color: p.ink3)),
        ]),
      ),
    );
  }
}

class _InviteRow extends StatelessWidget {
  const _InviteRow({required this.code, this.from});
  final String code;
  final String? from;

  @override
  Widget build(BuildContext context) {
    final invite = AskProtocol.decodeInvite(code);
    if (invite == null) return const SizedBox.shrink();
    final who = (from == null || from!.isEmpty) ? 'Bạn cùng nhóm' : from!;
    return _AlertRow(
      icon: AppIcons.calendarPlus,
      tone: Tone.group,
      title: '$who hỏi giờ: ${invite.title}',
      sub: '${invite.slots.length} khung giờ · trả lời được/không, lịch của bạn không rời máy',
      action: 'Trả lời',
      onTap: () => pushScreen(context, AskAnswerScreen(invite: invite, from: who)),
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
    );
  }
}
