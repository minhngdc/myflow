import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/ids.dart';
import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../groups/reschedule_sheet.dart';
import '../groups/swap_screen.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/kind_style.dart';
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';

const _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// Chi tiết môn hoặc ca (màn 8): giờ, phòng, quy tắc lặp, lịch sử thay đổi, ảnh nguồn.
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
<<<<<<< Updated upstream
            body: const EmptyState(icon: LucideIcons.calendarX, title: 'Buổi này không còn', message: 'Có thể đã bị xoá.'),
=======
            body: const EmptyState(
                icon: AppIcons.calendarX, title: 'Sự kiện này không còn', message: 'Có thể đã bị xoá.'),
>>>>>>> Stashed changes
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
    final profile = Profile.of(data.profile);
    final tone = kindTone(ev.kind);
    final xs = data.exceptions.where((x) => x.eventId == ev.id).toList()
      ..sort((a, b) => a.originalDate.compareTo(b.originalDate));
    final horizon = addDays(dateOnly(now), 56);
    final all = data.occurrences(dateOnly(now), horizon);
    final upcoming = all.where((o) => o.event.id == ev.id && o.end.isAfter(now)).take(6).toList();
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
      _ => 'Không nhắc',
    };
    final team = ev.teamId == null ? null : data.team(ev.teamId!);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ev.isPrivate ? 'Riêng tư' : ev.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('${eventKindLabel(ev.kind)}${ev.weekly ? ' · lặp hằng tuần' : ''}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.ink2)),
        ]),
        actions: [
<<<<<<< Updated upstream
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
=======
          PopupMenuButton<String>(
            tooltip: 'Thêm',
            icon: const Icon(AppIcons.ellipsisVertical),
            onSelected: (v) {
              if (v == 'phone') writeEventsToPhone(context, ref, [ev]);
              if (v == 'cover') pickAndSaveCover(context, ref, 'cover_event_${ev.id}', title: 'Ảnh cho “${ev.title}”');
>>>>>>> Stashed changes
            },
          ),
        ],
      ),
      body: FlowList(bottom: 32, children: [
        FlowCard(
          tone: tone,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
<<<<<<< Updated upstream
              ToneChip(eventKindLabel(ev.kind), icon: kindIcon(ev.kind), tone: tone),
=======
              ToneChip(editableKindLabel(ev.kind), icon: kindIcon(ev.kind), tone: tone),
              if (ev.recurring) ...[const SizedBox(width: 6), const ToneChip('Lặp', icon: AppIcons.repeat)],
>>>>>>> Stashed changes
              const Spacer(),
              if (team != null) ToneChip(team.name, icon: AppIcons.users, tone: Tone.group),
            ]),
<<<<<<< Updated upstream
            TitleL(ev.isPrivate ? 'Riêng tư · chỉ bạn thấy' : ev.title,
                margin: const EdgeInsets.only(top: 8, bottom: 6)),
            KvList([
              if (ev.weekly)
                ('Lặp', 'Hằng tuần · ${weekdayName(ev.start)}${tiet == null ? '' : ' · ${profile.unit} $tiet'}'),
              if (!ev.weekly) ('Ngày', '${weekdayName(ev.start)} ${dmy(ev.start)}'),
              ('Giờ', '${hm(ev.start)}–${hm(ev.end)}'),
              (place, ev.location ?? '—'),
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
                label: 'Nhờ đổi ca',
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
=======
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
              const LeadIcon(AppIcons.timer, tone: Tone.deadline, size: 36),
              const SizedBox(width: 12),
              const Expanded(child: Text('Đếm ngược', style: TextStyle(fontWeight: FontWeight.w800))),
              Text(countdown.label(now),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.strong(Tone.deadline))),
            ]),
          ),
        if (clashWith.isNotEmpty)
          NoteBox(
            icon: AppIcons.triangleAlert,
            tone: Tone.alert,
            margin: const EdgeInsets.only(bottom: 12),
            child: Text('Trùng giờ với ${clashWith.join(', ')}. Chỉ cảnh báo, không tự xoá gì.'),
          ),
        if (gap != null)
          NoteBox(
            icon: AppIcons.timer,
            tone: Tone.deadline,
            margin: const EdgeInsets.only(bottom: 12),
            child: Text('Hai buổi cách nhau ${gap.minutes} phút (khoảng đệm bạn chọn ${data.gapMinutes} phút).'),
          ),
        Row(children: [
          Expanded(
            child: ToneButton(
              label: 'Sửa',
              icon: AppIcons.pencil,
              onPressed: () => pushScreen(context, EventEditorScreen(event: ev, occStart: occ.start, occEnd: occ.end)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: doDelete,
              icon: const Icon(AppIcons.trash2, size: 18),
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
              icon: const Icon(AppIcons.clockArrowUp, size: 18),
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
              lead: const LeadIcon(AppIcons.image, tone: Tone.klass, size: 36),
              title: 'Ảnh hoặc tin gốc',
              subtitle: 'Mở đúng bản đã chia sẻ, có khung chữ đã đọc',
              chevron: true,
              dense: true,
              onTap: () => pushScreen(context, SourceViewerScreen(sourceId: ev.sourceId!)),
            ),
          ListRow(
            lead: LeadIcon(link ? AppIcons.link : AppIcons.mapPin, tone: Tone.group, size: 36),
            title: link ? 'Link họp' : 'Nơi đến',
            subtitle: occ.location ?? 'Chưa có địa điểm',
            dense: true,
          ),
          SwitchListTile(
            value: ev.pinned,
            secondary: const LeadIcon(AppIcons.timer, tone: Tone.deadline, size: 36),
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
                lead: LeadIcon(o.extra ? AppIcons.circlePlus : (o.changed ? AppIcons.mapPin : kindIcon(ev.kind)),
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
>>>>>>> Stashed changes
              ),
          ]),
        ),
        SectionHeader(ev.weekly ? 'Các buổi sắp tới' : 'Buổi này'),
        ListGroup(children: [
          for (final o in upcoming)
            ListRow(
              lead: LeadIcon(
                clash(o)
                    ? LucideIcons.triangleAlert
                    : (o.extra
                        ? LucideIcons.circlePlus
                        : (o.changed ? LucideIcons.mapPin : kindIcon(ev.kind))),
                tone: clash(o) ? Tone.alert : (o.changed ? Tone.suggest : tone),
              ),
              title:
                  '${weekdayName(o.start)} ${dm(o.start)}${sameDay(o.start, now) ? ' · hôm nay' : ''}${o.extra ? ' · Học bù' : ''}',
              subtitle: '${hm(o.start)}–${hm(o.end)}${o.location == null ? '' : ' · ${o.location}'}'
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
            const ListRow(title: 'Không còn buổi nào sắp tới', subtitle: 'Buổi đã qua hoặc học kỳ đã kết thúc'),
        ]),
        const SectionHeader('Lịch sử thay đổi'),
        ListGroup(children: [
          for (final x in xs.reversed)
            ListRow(
<<<<<<< Updated upstream
              lead: const LeadIcon(LucideIcons.history),
=======
              lead: const LeadIcon(AppIcons.history, size: 36),
>>>>>>> Stashed changes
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
<<<<<<< Updated upstream
          if (ev.sourceId != null)
            ListRow(
              lead: const LeadIcon(LucideIcons.image),
              title: 'Tạo từ ${ev.weekly ? 'ảnh thời khoá biểu' : 'ảnh hoặc tin nhắn'}',
              subtitle: 'Chạm để mở ảnh gốc có khung chữ đã đọc',
              chevron: true,
              onTap: () => pushScreen(context, SourceViewerScreen(sourceId: ev.sourceId!)),
            ),
          if (xs.isEmpty && ev.sourceId == null)
            const ListRow(title: 'Chưa có thay đổi nào', subtitle: 'Tin nghỉ, dời phòng, học bù sẽ hiện ở đây'),
=======
          ListRow(
            lead: LeadIcon(ev.sourceId == null ? AppIcons.pencilLine : AppIcons.image, size: 36),
            title: ev.sourceId == null ? 'Tạo thủ công' : 'Tạo từ ảnh hoặc tin nhắn',
            subtitle: ev.sourceId == null ? 'Bạn tự thêm vào lịch' : 'Bạn đã duyệt trước khi ghi',
            dense: true,
          ),
>>>>>>> Stashed changes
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
                  child: Text('Bắt đầu ${start.format(ctx)}'),
                ),
              ),
              const SizedBox(width: 8),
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
    if (!e.isAfter(s)) e = s.add(ev.end.difference(ev.start));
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
