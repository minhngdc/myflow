import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/lunar_calendar.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../groups/quick_message.dart';
import '../groups/reschedule_sheet.dart';
import '../memory/memory_actions.dart';
import '../groups/swap_screen.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';

const _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// Chi tiết sự kiện (màn 8): giờ, nơi, quy tắc lặp, lịch sử thay đổi, ảnh nguồn, khoảnh khắc.
/// Hoàn tác một thay đổi là xoá đúng một dòng ngoại lệ.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.eventId, this.focus});
  final String eventId;
  final DateTime? focus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (data) {
        CalEvent? ev;
        for (final e in data.events) {
          if (e.id == eventId) ev = e;
        }
        if (ev == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
                icon: LucideIcons.calendarX, title: 'Buổi này không còn', message: 'Có thể đã bị xoá.'),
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
    final xs = data.exceptions.where((x) => x.eventId == ev.id).toList()
      ..sort((a, b) => a.originalDate.compareTo(b.originalDate));
    final horizon = addDays(dateOnly(now), ev.lunar ? 800 : 56);
    final all = data.occurrences(dateOnly(now), horizon);
    final upcoming = all
        .where((o) => o.event.id == ev.id && (o.end.isAfter(now) || (ev.isDeadline && o.start.isAfter(now))))
        .take(ev.lunar ? 2 : 6)
        .toList();
    final pastOcc = data
        .occurrences(addDays(dateOnly(now), -60), now)
        .where((o) => o.event.id == ev.id && o.end.isBefore(now))
        .toList();
    final momentsHere = [
      for (final o in pastOcc.reversed)
        if (data.momentFor(o) != null) data.momentFor(o)!
    ];
    final lunarDate = LunarCalendar.fromSolar(ev.start);
    final cancels = xs.where((x) => x.action == 'cancel' && !x.originalDate.isBefore(dateOnly(now))).toList();
    final clashes = ConflictDetector().find(all).where((c) => c.reason == 'overlap');
    bool clash(Occurrence o) => clashes
        .any((c) => (c.a.event.id == ev.id && c.a.start == o.start) || (c.b.event.id == ev.id && c.b.start == o.start));
    String? clashWith(Occurrence o) {
      for (final c in clashes) {
        if (c.a.event.id == ev.id && c.a.start == o.start) return c.b.event.title;
        if (c.b.event.id == ev.id && c.b.start == o.start) return c.a.event.title;
      }
      return null;
    }

    final startMin = ev.start.hour * 60 + ev.start.minute;
    final endMin = ev.end.hour * 60 + ev.end.minute;
    String? tiet;
    final ps = data.periods.periods;
    for (var a = 0; a < ps.length; a++) {
      if (ps[a][0] != startMin) continue;
      for (var b = a; b < ps.length; b++) {
        if (ps[b][1] == endMin) tiet = '${a + 1}–${b + 1}';
      }
    }
    final until = ev.until;
    final sessions = ev.weekly && until != null ? until.difference(ev.start).inDays ~/ 7 + 1 : 1;
    final rrule = ev.weekly
        ? 'FREQ=WEEKLY;BYDAY=${_byDay[ev.start.weekday - 1]}${until == null ? '' : ';UNTIL=${until.year}${two(until.month)}${two(until.day)}'}'
        : null;
    final place = ev.kind == EventKind.shift ? 'Chi nhánh' : (ev.kind == EventKind.klass ? 'Phòng' : 'Địa điểm');
    final remind = switch (ev.kind) {
      EventKind.klass => data.flag('rem_class') ? '30 phút trước · báo ngay khi đổi phòng' : 'Đã tắt',
      EventKind.shift => data.flag('rem_shift') ? '45 phút trước' : 'Đã tắt',
      EventKind.exam => data.flag('rem_exam') ? '1 ngày và 60 phút trước' : 'Đã tắt',
      EventKind.deadline => data.flag('rem_deadline') ? '1 ngày và 3 giờ trước' : 'Đã tắt',
      _ => ev.isPrivate ? 'Không nhắc' : (data.flag('rem_meet') ? '45 phút trước' : 'Đã tắt'),
    };
    final canMoment = (ev.kind == EventKind.meeting || ev.kind == EventKind.event) && !ev.isPrivate;
    final nextOcc = upcoming.isEmpty ? null : upcoming.first;
    final team = ev.teamId == null ? null : data.team(ev.teamId!);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ev.isPrivate ? 'Riêng tư' : ev.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('${eventKindLabel(ev.kind)}${ev.weekly ? ' · lặp hằng tuần' : (ev.lunar ? ' · lặp theo âm lịch' : '')}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.ink2)),
        ]),
        actions: [
          IconButton(tooltip: 'Sửa', icon: const Icon(LucideIcons.pencil), onPressed: () => _edit(context, ref)),
          IconButton(
            tooltip: 'Xoá',
            icon: const Icon(LucideIcons.trash2),
            onPressed: () async {
              final nav = Navigator.of(context);
              if (!await confirmDialog(context, 'Xoá “${ev.title}”?',
                  message: ev.weekly ? 'Xoá cả quy tắc lặp và mọi thay đổi của môn này.' : null,
                  ok: 'Xoá',
                  danger: true)) {
                return;
              }
              final repo = await ref.read(repoProvider.future);
              await repo.deleteEvent(ev.id);
              ref.invalidate(appDataProvider);
              nav.pop();
            },
          ),
        ],
      ),
      body: FlowList(bottom: 32, children: [
        FlowCard(
          tone: tone,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ToneChip(eventKindLabel(ev.kind), icon: kindIcon(ev.kind), tone: tone),
              const Spacer(),
              if (team != null) ToneChip(team.name, icon: LucideIcons.users, tone: Tone.group),
            ]),
            TitleL(ev.isPrivate ? 'Riêng tư · chỉ bạn thấy' : ev.title,
                margin: const EdgeInsets.only(top: 8, bottom: 6)),
            KvList([
              if (ev.weekly) ('Lặp', 'Hằng tuần · ${weekdayName(ev.start)}${tiet == null ? '' : ' · tiết $tiet'}'),
              if (ev.lunar) ('Lặp', 'Hằng năm · ${LunarCalendar.label(lunarDate)} âm lịch'),
              if (ev.lunar && nextOcc != null) ('Lần tới', '${weekdayName(nextOcc.start)} ${dmy(nextOcc.start)}'),
              if (!ev.weekly && !ev.lunar)
                (
                  ev.isDeadline ? 'Hạn' : 'Ngày',
                  '${weekdayName(ev.start)} ${dmy(ev.start)}${ev.isDeadline ? ' · ${hm(ev.start)}' : ''}'
                ),
              if (!ev.isDeadline) ('Giờ', '${hm(ev.start)}–${hm(ev.end)}'),
              if (!ev.isDeadline || ev.location != null) (place, ev.location ?? '—'),
              if (ev.weekly) ('Học kỳ', '${dmy(ev.start)} → ${until == null ? '…' : dmy(until)} · $sessions buổi'),
              ('Nhắc', remind),
            ]),
          ]),
        ),
        if (rrule != null) CodeBox('rrule: $rrule'),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => writeEventsToPhone(context, ref, [ev]),
              icon: const Icon(LucideIcons.calendarCheck),
              label: const Text('Ghi vào lịch điện thoại'),
            ),
            if (ev.kind == EventKind.shift)
              ToneButton(
                label: 'Nhờ thay ca',
                icon: LucideIcons.arrowLeftRight,
                tone: Tone.alert,
                soft: true,
                onPressed: () => pushScreen(context, SwapScreen(shiftEventId: ev.id, shiftStart: focus ?? ev.start)),
              ),
            if (ev.kind == EventKind.meeting && upcoming.isNotEmpty)
              ToneButton(
                label: 'Gửi mã xin dời',
                icon: LucideIcons.send,
                tone: Tone.alert,
                soft: true,
                onPressed: () => showRescheduleSheet(context, upcoming.first, data.myName),
              ),
          ]),
        ),
        if (ev.kind == EventKind.meeting && nextOcc != null && nextOcc.start.difference(now).inHours < 48)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: QuickMessageCard(meeting: nextOcc, margin: EdgeInsets.zero)),

        // ---- Lịch nhớ: đếm ngược (N4), lặp âm lịch (N7) ----
        if (!ev.weekly) ...[
          const SectionHeader('Lịch nhớ'),
          ListGroup(children: [
            SwitchListTile(
              value: ev.pinned,
              title: const Text('Đếm ngược trên Hôm nay', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Sinh nhật, kỷ niệm, vé, ngày thi. Hiện cả trên widget.'),
              secondary: const LeadIcon(LucideIcons.timer, tone: Tone.deadline),
              onChanged: (v) => _save(ref, ev.copyWith(pinned: v)),
            ),
            if (!ev.isDeadline && ev.kind != EventKind.klass && ev.kind != EventKind.shift)
              SwitchListTile(
                value: ev.lunar,
                title: const Text('Lặp hằng năm theo âm lịch', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${LunarCalendar.label(lunarDate)} âm lịch · giỗ, sinh nhật âm'),
                secondary: const LeadIcon(LucideIcons.moon, tone: Tone.suggest),
                onChanged: (v) => _save(ref, ev.copyWith(lunar: v)),
              ),
          ]),
        ],

        // ---- Khoảnh khắc (N3) ----
        if (canMoment && (pastOcc.isNotEmpty || momentsHere.isNotEmpty)) ...[
          SectionHeader('Khoảnh khắc', count: momentsHere.isEmpty ? null : momentsHere.length),
          if (momentsHere.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in momentsHere) MomentThumb(m, size: 76, radius: 16),
              ]),
            ),
          if (pastOcc.isNotEmpty && data.momentFor(pastOcc.last) == null)
            OutlinedButton.icon(
              onPressed: () => showMomentSheet(context, ref, o: pastOcc.last),
              icon: const Icon(LucideIcons.imagePlus, size: 18),
              label: Text('Hôm ${dm(pastOcc.last.start)} thế nào?'),
            ),
        ],

        SectionHeader(ev.weekly ? 'Các buổi sắp tới' : (ev.lunar ? 'Các năm tới' : 'Buổi này')),
        ListGroup(children: [
          for (final o in upcoming)
            ListRow(
              lead: LeadIcon(
                clash(o)
                    ? LucideIcons.triangleAlert
                    : (o.extra ? LucideIcons.circlePlus : (o.changed ? LucideIcons.mapPin : kindIcon(ev.kind))),
                tone: clash(o) ? Tone.alert : (o.changed ? Tone.suggest : tone),
              ),
              title: '${weekdayName(o.start)} ${ev.lunar ? dmy(o.start) : dm(o.start)}'
                  '${sameDay(o.start, now) ? ' · hôm nay' : ''}${o.extra ? ' · Học bù' : ''}',
              subtitle:
                  '${ev.isDeadline ? 'Hạn ${hm(o.start)}' : '${hm(o.start)}–${hm(o.end)}'}${o.location == null ? '' : ' · ${o.location}'}'
                  '${o.changed && !o.extra && o.location != ev.location ? ' thay vì ${ev.location}' : ''}',
              trailing: clash(o)
                  ? ToneChip('Trùng ${clashWith(o) ?? ''}'.trim(), tone: Tone.alert)
                  : (o.changed
                      ? const ToneChip('Ngoại lệ', tone: Tone.suggest)
                      : (focus != null && o.start == focus ? const ToneChip('Đang xem', tone: Tone.klass) : null)),
            ),
          for (final x in cancels)
            ListRow(
              lead: const LeadIcon(LucideIcons.calendarX),
              title: '${weekdayName(x.originalDate)} ${dm(x.originalDate)}',
              strike: true,
              subtitle: 'Nghỉ theo thông báo',
            ),
          if (upcoming.isEmpty && cancels.isEmpty)
            ListRow(
                title: ev.isDeadline ? 'Hạn đã qua' : 'Không còn buổi nào sắp tới',
                subtitle: ev.isDeadline
                    ? 'Mốc này nằm lại trong lịch để bạn xem lại'
                    : 'Buổi đã qua hoặc học kỳ đã kết thúc'),
        ]),
        const SectionHeader('Lịch sử thay đổi'),
        ListGroup(children: [
          for (final x in xs.reversed)
            ListRow(
              lead: const LeadIcon(LucideIcons.history),
              title: '${dm(x.originalDate)} · ${_actionLabel(x)}',
              subtitle: x.sourceId == null ? 'Bạn sửa tay' : 'Từ thông báo · chạm để xem nguồn',
              onTap: x.sourceId == null ? null : () => pushScreen(context, SourceViewerScreen(sourceId: x.sourceId!)),
              trailing: TextButton(
                onPressed: () async {
                  final repo = await ref.read(repoProvider.future);
                  await repo.deleteException(x.id);
                  ref.invalidate(appDataProvider);
                  if (context.mounted) {
                    showFlowSnack(context, 'Đã hoàn tác: xoá 1 dòng ngoại lệ', action: 'Làm lại', onAction: () async {
                      await repo.insertException(x);
                      ref.invalidate(appDataProvider);
                    });
                  }
                },
                child: const Text('Hoàn tác'),
              ),
            ),
          if (ev.sourceId != null)
            ListRow(
              lead: const LeadIcon(LucideIcons.image),
              title: 'Tạo từ ${ev.weekly ? 'ảnh lịch dạng lưới' : 'ảnh hoặc tin nhắn'}',
              subtitle: 'Chạm để mở ảnh gốc có khung chữ đã đọc',
              chevron: true,
              onTap: () => pushScreen(context, SourceViewerScreen(sourceId: ev.sourceId!)),
            ),
          if (xs.isEmpty && ev.sourceId == null)
            const ListRow(title: 'Chưa có thay đổi nào', subtitle: 'Tin nghỉ, dời phòng, học bù sẽ hiện ở đây'),
        ]),
        if (ev.weekly) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _addException(context, ref, upcoming),
            icon: const Icon(LucideIcons.calendarPlus),
            label: const Text('Báo nghỉ hoặc đổi phòng một buổi'),
          ),
        ],
      ]),
    );
  }

  Future<void> _save(WidgetRef ref, CalEvent e) async {
    final repo = await ref.read(repoProvider.future);
    await repo.insertEvent(e);
    ref.invalidate(appDataProvider);
  }

  static String _actionLabel(EventException x) {
    switch (x.action) {
      case 'cancel':
        return 'Nghỉ';
      case 'extra':
        return 'Học bù ${x.newStart == null ? '' : '${weekdayName(x.newStart!)} ${dm(x.newStart!)} ${hm(x.newStart!)}'}${x.newLocation == null ? '' : ' · ${x.newLocation}'}';
      default:
        return 'Dời ${x.newLocation == null ? 'giờ' : 'phòng → ${x.newLocation}'}${x.newStart == null ? '' : ' · ${hm(x.newStart!)}'}';
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final title = TextEditingController(text: ev.title);
    final room = TextEditingController(text: ev.location ?? '');
    var start = TimeOfDay.fromDateTime(ev.start);
    var end = TimeOfDay.fromDateTime(ev.end);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Sửa'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Tên')),
            const SizedBox(height: 10),
            TextField(controller: room, decoration: const InputDecoration(labelText: 'Phòng / địa điểm')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: ctx, initialTime: start);
                    if (t != null) setState(() => start = t);
                  },
                  child: Text('${ev.isDeadline ? 'Hạn' : 'Bắt đầu'} ${start.format(ctx)}'),
                ),
              ),
              if (!ev.isDeadline) const SizedBox(width: 8),
              if (!ev.isDeadline)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final t = await showTimePicker(context: ctx, initialTime: end);
                      if (t != null) setState(() => end = t);
                    },
                    child: Text('Kết thúc ${end.format(ctx)}'),
                  ),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final s = DateTime(ev.start.year, ev.start.month, ev.start.day, start.hour, start.minute);
    var e = DateTime(ev.start.year, ev.start.month, ev.start.day, end.hour, end.minute);
    if (ev.isDeadline) {
      e = s;
    } else if (!e.isAfter(s)) {
      e = s.add(ev.end.difference(ev.start));
    }
    final repo = await ref.read(repoProvider.future);
    await repo.insertEvent(CalEvent(
      id: ev.id,
      kind: ev.kind,
      title: title.text.trim().isEmpty ? ev.title : title.text.trim(),
      location: room.text.trim().isEmpty ? null : room.text.trim(),
      start: s,
      end: e,
      weekly: ev.weekly,
      until: ev.until,
      sourceId: ev.sourceId,
      teamId: ev.teamId,
      isPrivate: ev.isPrivate,
      lunar: ev.lunar,
      pinned: ev.pinned,
    ));
    ref.invalidate(appDataProvider);
  }

  Future<void> _addException(BuildContext context, WidgetRef ref, List<Occurrence> upcoming) async {
    final plain = upcoming.where((o) => !o.extra).toList();
    if (plain.isEmpty) return;
    var target = plain.first;
    var cancel = true;
    final room = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Thay đổi một buổi'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<Occurrence>(
              initialValue: target,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Buổi'),
              items: [
                for (final o in plain)
                  DropdownMenuItem(value: o, child: Text('${weekdayName(o.start)} ${dm(o.start)} · ${hm(o.start)}')),
              ],
              onChanged: (v) => setState(() => target = v ?? target),
            ),
            const SizedBox(height: 12),
            FlowSegmented<bool>(
              values: const [true, false],
              labels: const ['Nghỉ', 'Đổi phòng'],
              selected: cancel,
              onChanged: (v) => setState(() => cancel = v),
            ),
            if (!cancel) ...[
              const SizedBox(height: 12),
              TextField(controller: room, decoration: const InputDecoration(labelText: 'Phòng mới')),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (!cancel && room.text.trim().isEmpty) return;
    final repo = await ref.read(repoProvider.future);
    await repo.insertException(EventException(
      id: newId(),
      eventId: ev.id,
      originalDate: dateOnly(target.start),
      action: cancel ? 'cancel' : 'move',
      newStart: cancel ? null : target.start,
      newEnd: cancel ? null : target.end,
      newLocation: cancel ? null : room.text.trim().toUpperCase(),
    ));
    ref.invalidate(appDataProvider);
  }
}
