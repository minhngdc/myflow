import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/lunar_calendar.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/wallpaper.dart';
import '../widgets/kind_style.dart';
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';
import 'event_actions.dart';
import 'event_editor_screen.dart';

/// Chi tiết sự kiện (V14 mục 10): giờ, địa điểm, nhắc, lặp, đếm ngược, túi sự kiện (ảnh gốc, nơi, link), dấu vết
/// và nguồn. Hành động: Sửa · Xoá · Dời 30 phút; sự kiện lặp luôn hỏi phạm vi; mọi thao tác có Hoàn tác.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.eventId, this.focus});
  final String eventId;

  /// Giờ bắt đầu của lần đang xem (với sự kiện lặp).
  final DateTime? focus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (data) {
        final ev = data.event(eventId);
        if (ev == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
                icon: LucideIcons.calendarX, title: 'Sự kiện này không còn', message: 'Có thể đã bị xoá.'),
          );
        }
        return _Body(ev: ev, data: data, focus: focus);
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.ev, required this.data, this.focus});
  final CalEvent ev;
  final AppData data;
  final DateTime? focus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final now = DateTime.now();
    final tone = kindTone(ev.kind);
    final horizon = addDays(dateOnly(now), ev.lunar || ev.repeat == Repeat.yearly ? 800 : 70);
    final mine = data.occurrences(addDays(dateOnly(now), -1), horizon).where((o) => o.event.id == ev.id).toList();
    // Lần đang xem: đúng giờ được mở, không thì lần sắp tới, không nữa thì chính sự kiện.
    Occurrence occ = Occurrence(ev, ev.start, ev.end, ev.location);
    final f = focus;
    if (f != null) {
      final hit = data.occurrences(dateOnly(f), addDays(dateOnly(f), 1)).where((o) => o.event.id == ev.id);
      if (hit.isNotEmpty) occ = hit.firstWhere((o) => o.start == f, orElse: () => hit.first);
    } else {
      final up = mine.where((o) => o.end.isAfter(now));
      if (up.isNotEmpty) occ = up.first;
    }
    final upcoming = mine.where((o) => o.end.isAfter(now)).take(ev.lunar ? 2 : 6).toList();
    final xs = data.exceptions.where((x) => x.eventId == ev.id).toList()
      ..sort((a, b) => a.originalDate.compareTo(b.originalDate));
    final dayOcc = data.occurrences(dateOnly(occ.start), addDays(dateOnly(occ.start), 1));
    final clashWith = ConflictDetector()
        .find(dayOcc)
        .where((c) =>
            (c.a.event.id == ev.id && c.a.start == occ.start) || (c.b.event.id == ev.id && c.b.start == occ.start))
        .map((c) => c.a.event.id == ev.id ? c.b.event.title : c.a.event.title)
        .toList();
    final gap = ConflictDetector.gaps(dayOcc, data.gapMinutes)
        .where((g) =>
            (g.a.event.id == ev.id && g.a.start == occ.start) || (g.b.event.id == ev.id && g.b.start == occ.start))
        .firstOrNull;
    final countdown = ev.pinned ? data.countdowns(now).where((c) => c.event.id == ev.id).firstOrNull : null;
    final team = ev.teamId == null ? null : data.team(ev.teamId!);
    final lunarDate = LunarCalendar.fromSolar(ev.start);
    final repeatText = ev.lunar
        ? 'Hằng năm · ${LunarCalendar.label(lunarDate)} âm lịch'
        : (ev.repeat == Repeat.weekly
            ? 'Hằng tuần · ${weekdayName(ev.start)}${ev.until == null ? '' : ' · đến ${dmy(ev.until!)}'}'
            : '${repeatLabels[ev.repeat]}${ev.until == null || ev.repeat == Repeat.none ? '' : ' · đến ${dmy(ev.until!)}'}');
    final remind = _remindLabel(ev, data);
    final link = ev.location != null && RegExp(r'https?://|meet\.|zoom\.').hasMatch(ev.location!);

    Future<void> doDelete() async {
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      var scope = EditScope.all;
      if (ev.recurring) {
        final s = await askScope(context, verb: 'Xoá', occStart: occ.start);
        if (s == null) return;
        scope = s;
      } else if (!context.mounted ||
          !await confirmDialog(context, 'Xoá “${ev.title}”?',
              message: 'Bạn có thể hoàn tác ngay sau khi xoá.', ok: 'Xoá', danger: true)) {
        return;
      }
      nav.pop();
      await deleteEventScoped(ref, messenger, event: ev, occStart: occ.start, scope: scope);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(eventKindLabel(ev.kind)),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: (v) {
              if (v == 'phone') writeEventsToPhone(context, ref, [ev]);
              if (v == 'cover') pickAndSaveCover(context, ref, 'cover_event_${ev.id}', title: 'Ảnh cho “${ev.title}”');
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'phone', child: Text('Ghi một bản sang lịch điện thoại')),
              if (ev.pinned) const PopupMenuItem(value: 'cover', child: Text('Đổi ảnh thẻ đếm ngược')),
            ],
          ),
        ],
      ),
      body: FlowList(bottom: 40, children: [
        FlowCard(
          tone: tone,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ToneChip(editableKindLabel(ev.kind), icon: kindIcon(ev.kind), tone: tone),
              if (ev.recurring) ...[const SizedBox(width: 6), const ToneChip('Lặp', icon: LucideIcons.repeat)],
              const Spacer(),
              if (team != null) ToneChip(team.name, icon: LucideIcons.users, tone: Tone.group),
            ]),
            TitleL(ev.isPrivate ? '${ev.title} · riêng tư' : ev.title,
                margin: const EdgeInsets.only(top: 8, bottom: 2)),
            Text('${weekdayName(occ.start)}, ${dmy(occ.start)}',
                style: TextStyle(fontWeight: FontWeight.w700, color: p.ink2)),
          ]),
        ),
        if (countdown != null)
          FlowCard(
            tone: Tone.deadline,
            child: Row(children: [
              const LeadIcon(LucideIcons.timer, tone: Tone.deadline, size: 36),
              const SizedBox(width: 12),
              const Expanded(child: Text('Đếm ngược', style: TextStyle(fontWeight: FontWeight.w800))),
              Text(countdown.label(now),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.strong(Tone.deadline))),
            ]),
          ),
        if (clashWith.isNotEmpty)
          NoteBox(
            icon: LucideIcons.triangleAlert,
            tone: Tone.alert,
            margin: const EdgeInsets.only(bottom: 12),
            child: Text('Trùng giờ với ${clashWith.join(', ')}. Chỉ cảnh báo, không tự xoá gì.'),
          ),
        if (gap != null)
          NoteBox(
            icon: LucideIcons.timer,
            tone: Tone.deadline,
            margin: const EdgeInsets.only(bottom: 12),
            child: Text('Hai buổi cách nhau ${gap.minutes} phút (khoảng đệm bạn chọn ${data.gapMinutes} phút).'),
          ),
        Row(children: [
          Expanded(
            child: ToneButton(
              label: 'Sửa',
              icon: LucideIcons.pencil,
              onPressed: () => pushScreen(context, EventEditorScreen(event: ev, occStart: occ.start, occEnd: occ.end)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: doDelete,
              icon: const Icon(LucideIcons.trash2, size: 18),
              label: const Text('Xoá'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: p.strong(Tone.alert),
                  side: BorderSide(color: p.base(Tone.alert).withValues(alpha: 0.5))),
            ),
          ),
        ]),
        if (occ.end.isAfter(now))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              onPressed: () => postponeOccurrence(ref, ScaffoldMessenger.of(context), occ),
              icon: const Icon(LucideIcons.clockArrowUp, size: 18),
              label: Text(ev.recurring ? 'Dời riêng lần này thêm 30 phút' : 'Dời thêm 30 phút'),
            ),
          ),
        const SectionHeader('Thông tin'),
        FlowCard(
          child: KvList([
            (
              'Giờ',
              ev.allDay
                  ? 'Cả ngày'
                  : '${hm(occ.start)}–${hm(occ.end)}${sameDay(occ.start, occ.end) ? '' : ' (${dm(occ.end)})'}'
            ),
            ('Địa điểm', occ.location ?? 'Chưa có'),
            ('Lặp', repeatText),
            ('Nhắc', remind),
            if (ev.notes != null) ('Ghi chú', ev.notes!),
          ]),
        ),

        // ---- Túi sự kiện ----
        const SectionHeader('Túi sự kiện'),
        ListGroup(inset: 60, children: [
          if (ev.sourceId != null)
            ListRow(
              lead: const LeadIcon(LucideIcons.image, tone: Tone.klass, size: 36),
              title: 'Ảnh hoặc tin gốc',
              subtitle: 'Mở đúng bản đã chia sẻ, có khung chữ đã đọc',
              chevron: true,
              dense: true,
              onTap: () => pushScreen(context, SourceViewerScreen(sourceId: ev.sourceId!)),
            ),
          ListRow(
            lead: LeadIcon(link ? LucideIcons.link : LucideIcons.mapPin, tone: Tone.group, size: 36),
            title: link ? 'Link họp' : 'Nơi đến',
            subtitle: occ.location ?? 'Chưa có địa điểm',
            dense: true,
          ),
          SwitchListTile(
            value: ev.pinned,
            secondary: const LeadIcon(LucideIcons.timer, tone: Tone.deadline, size: 36),
            title: const Text('Đếm ngược · dịp đặc biệt', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Hiện ở Hôm nay (tối đa 2) và Túi sự kiện'),
            onChanged: (v) async {
              final repo = await ref.read(repoProvider.future);
              await repo.insertEvent(ev.copyWith(pinned: v));
              ref.invalidate(appDataProvider);
            },
          ),
        ]),
        if (ev.sourceId == null)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Muted('Vé, mã gốc chỉ có khi sự kiện đọc từ ảnh. MyFlow không tự tạo mã vé.', size: 12.5),
          ),

        if (ev.recurring) ...[
          SectionHeader(ev.lunar ? 'Các năm tới' : 'Các lần sắp tới'),
          ListGroup(children: [
            for (final o in upcoming)
              ListRow(
                lead: LeadIcon(o.extra ? LucideIcons.circlePlus : (o.changed ? LucideIcons.mapPin : kindIcon(ev.kind)),
                    tone: o.changed ? Tone.suggest : tone, size: 36),
                title:
                    '${weekdayName(o.start)} ${ev.lunar ? dmy(o.start) : dm(o.start)}${sameDay(o.start, now) ? ' · hôm nay' : ''}',
                subtitle: '${hm(o.start)}–${hm(o.end)}${o.location == null ? '' : ' · ${o.location}'}',
                trailing: o.start == occ.start ? const ToneChip('Đang xem', tone: Tone.klass) : null,
                dense: true,
                onTap: o.start == occ.start
                    ? null
                    : () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => EventDetailScreen(eventId: ev.id, focus: o.start))),
              ),
            if (upcoming.isEmpty) const ListRow(title: 'Không còn lần nào sắp tới'),
          ]),
        ],

        // ---- Dấu vết & nguồn (mục 6.2) ----
        const SectionHeader('Dấu vết & nguồn'),
        ListGroup(children: [
          for (final x in xs.reversed)
            ListRow(
              lead: const LeadIcon(LucideIcons.history, size: 36),
              title: '${dm(x.originalDate)} · ${_actionLabel(x)}',
              subtitle: x.sourceId == null ? 'Bạn sửa tay' : 'Từ thông báo · chạm để xem nguồn',
              dense: true,
              onTap: x.sourceId == null ? null : () => pushScreen(context, SourceViewerScreen(sourceId: x.sourceId!)),
              trailing: TextButton(
                onPressed: () async {
                  final repo = await ref.read(repoProvider.future);
                  await repo.deleteException(x.id);
                  ref.invalidate(appDataProvider);
                  if (context.mounted) {
                    undoSnack(ScaffoldMessenger.of(context), 'Đã bỏ thay đổi ngày ${dm(x.originalDate)}', () async {
                      await repo.insertException(x);
                      ref.invalidate(appDataProvider);
                    });
                  }
                },
                child: const Text('Bỏ'),
              ),
            ),
          ListRow(
            lead: LeadIcon(ev.sourceId == null ? LucideIcons.pencilLine : LucideIcons.image, size: 36),
            title: ev.sourceId == null ? 'Tạo thủ công' : 'Tạo từ ảnh hoặc tin nhắn',
            subtitle: ev.sourceId == null ? 'Bạn tự thêm vào lịch' : 'Bạn đã duyệt trước khi ghi',
            dense: true,
          ),
        ]),
      ]),
    );
  }

  static String _remindLabel(CalEvent ev, AppData data) {
    final m = ev.reminderMin;
    if (m != null) return reminderChoices[m] ?? '$m phút trước';
    if (ev.isPrivate) return 'Không nhắc';
    return switch (ev.kind) {
      EventKind.klass => data.flag('rem_class') ? '30 phút trước' : 'Đã tắt',
      EventKind.shift => data.flag('rem_shift') ? '45 phút trước' : 'Đã tắt',
      EventKind.exam => data.flag('rem_exam') ? '1 ngày và 60 phút trước' : 'Đã tắt',
      EventKind.trip => data.flag('rem_meet') ? '1 ngày và 2 giờ trước' : 'Đã tắt',
      _ => data.flag('rem_meet') ? '45 phút trước' : 'Đã tắt',
    };
  }

  static String _actionLabel(EventException x) => switch (x.action) {
        'cancel' => 'Bỏ lần này',
        'extra' =>
          'Buổi bù ${x.newStart == null ? '' : '${weekdayName(x.newStart!)} ${dm(x.newStart!)} ${hm(x.newStart!)}'}${x.newLocation == null ? '' : ' · ${x.newLocation}'}',
        _ =>
          'Dời ${x.newLocation == null ? 'giờ' : 'phòng → ${x.newLocation}'}${x.newStart == null ? '' : ' · ${hm(x.newStart!)}'}',
      };
}
