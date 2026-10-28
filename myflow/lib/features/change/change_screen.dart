import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/change_reconciler.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/occurrence.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';

/// Đối chiếu thay đổi (màn 6): tin đổi lịch không tạo sự kiện mới, mà sửa đúng buổi đã có
/// bằng một dòng ngoại lệ, rồi kiểm lại trùng giờ và thời gian di chuyển (B1, B2, B4).
class ChangeScreen extends ConsumerStatefulWidget {
  const ChangeScreen({super.key, this.initialText});
  final String? initialText;

  @override
  ConsumerState<ChangeScreen> createState() => _ChangeScreenState();
}

class _Item {
  _Item(this.notice, this.scores, this.match);
  final ChangeNotice notice;
  final List<MatchScore> scores;
  Occurrence? match;
}

class _ChangeScreenState extends ConsumerState<ChangeScreen> {
  late final TextEditingController _text = TextEditingController(text: widget.initialText ?? '');
  final _reconciler = ChangeReconciler();
  List<_Item>? _items;
  List<String>? _appliedIds;
  DateTime _anchor = DateTime.now();

  @override
  void initState() {
    super.initState();
    if ((widget.initialText ?? '').isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _analyze());
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final c = await Clipboard.getData(Clipboard.kTextPlain);
    final t = c?.text ?? '';
    if (t.trim().isEmpty) {
      if (mounted) showFlowSnack(context, 'Bộ nhớ tạm đang trống. Chép tin trong Zalo rồi thử lại.');
      return;
    }
    setState(() => _text.text = t);
    await _analyze();
  }

  List<Occurrence> _candidates(AppData data, ChangeNotice n) {
    final center = n.date ?? dateOnly(_anchor);
    return data
        .occurrences(center.subtract(const Duration(days: 7)), center.add(const Duration(days: 8)))
        .where((o) => !o.extra && !o.event.isPrivate && o.event.kind != EventKind.meeting)
        .toList();
  }

  Future<void> _analyze() async {
    final data = await ref.read(appDataProvider.future);
    _anchor = DateTime.now();
    final parser = VnDateTimeParser(periods: data.periods);
    final notices = _reconciler.parseNotices(_text.text, _anchor, parser);
    final items = <_Item>[];
    for (final n in notices) {
      final cands = _candidates(data, n);
      final scores = _reconciler.table(n, cands, limit: 6);
      final best = scores.isNotEmpty && scores.first.total >= _reconciler.theta ? scores.first.occurrence : null;
      items.add(_Item(n, scores, best));
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _appliedIds = null;
    });
    FocusScope.of(context).unfocus();
  }

  List<EventException> _exceptions() => [
        for (final it in _items ?? const <_Item>[])
          if (it.match != null) _reconciler.toException(it.notice, it.match!, id: newId()),
      ];

  Future<void> _apply() async {
    final xs = _exceptions();
    if (xs.isEmpty) return;
    final ids = await ref.read(captureProvider).applyExceptions(xs);
    if (!mounted) return;
    setState(() => _appliedIds = ids);
    showFlowSnack(context, 'Đã sửa ${xs.length} buổi bằng ${xs.length} dòng ngoại lệ. Đã đặt nhắc đổi phòng.',
        action: 'Hoàn tác', onAction: _undo);
  }

  Future<void> _undo() async {
    final ids = _appliedIds;
    if (ids == null) return;
    await ref.read(captureProvider).removeExceptions(ids);
    if (!mounted) return;
    setState(() => _appliedIds = null);
    showFlowSnack(context, 'Đã hoàn tác: xoá ${ids.length} dòng ngoại lệ');
  }

  Future<void> _pickOther(AppData data, _Item it) async {
    final cands = _candidates(data, it.notice);
    final picked = await showModalBottomSheet<Occurrence>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Chọn buổi bị ảnh hưởng', style: ctx.text.titleMedium),
            const Muted('Các buổi trong ±7 ngày quanh ngày ghi trong tin'),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: ListGroup(children: [
                  for (final o in cands)
                    ListRow(
                      title: '${o.event.title} · ${weekdayName(o.start)} ${dm(o.start)}',
                      subtitle: '${hm(o.start)}–${hm(o.end)}${o.location == null ? '' : ' · ${o.location}'}',
                      onTap: () => Navigator.pop(ctx, o),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    if (picked != null) setState(() => it.match = picked);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Đối chiếu thay đổi')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) => FlowList(bottom: 32, children: [
          const SectionHeader('Tin đổi lịch', first: true),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 8,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText:
                  'Dán tin từ nhóm lớp, ví dụ: “Lớp Kinh tế lượng thứ 5 tuần sau nghỉ, học bù CN tiết 1-3 phòng N2-201”',
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(AppIcons.clipboardPaste),
                label: const Text('Dán từ bộ nhớ'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ToneButton(
                label: 'Đối chiếu',
                icon: AppIcons.search,
                onPressed: _text.text.trim().isEmpty && widget.initialText == null ? null : _analyze,
              ),
            ),
          ]),
          if (_items != null) ..._result(context, data, _items!),
        ]),
      ),
    );
  }

  List<Widget> _result(BuildContext context, AppData data, List<_Item> items) {
    final p = context.flow;
    if (items.isEmpty) {
      return [
        const SizedBox(height: 16),
        NoteBox.text(
          'Không thấy tin nghỉ, dời phòng, học bù hay đổi giờ trong đoạn chữ này. '
          'Nếu là lịch mới, dùng Thêm ảnh hoặc Gõ nhanh.',
          icon: AppIcons.info,
        ),
      ];
    }
    final xs = _exceptions();
    final after = expandOccurrences(data.events, [...data.exceptions, ...xs],
        dateOnly(_anchor).subtract(const Duration(days: 7)), addDays(dateOnly(_anchor), 21));
    final affectedDays = {
      for (final it in items)
        if (it.match != null) ...[
          dateOnly(it.match!.start),
          if (it.notice.newStart != null) dateOnly(it.notice.newStart!)
        ]
    };
    final detector = ConflictDetector(campusByPrefix: data.campusPrefixes, travelMin: data.travelTimes);
    final dayConflicts = detector.find(after.where((o) => affectedDays.contains(dateOnly(o.start))).toList());
    final applied = _appliedIds != null;

    return [
      const SectionHeader('Tin được chia sẻ'),
      FlowCard(
        radius: 20,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow('Đọc lúc ${hm(_anchor)} · ${items.length} thay đổi', icon: AppIcons.messageCircle),
          const SizedBox(height: 6),
          Text(_text.text.trim(), style: const TextStyle(fontSize: 13.5)),
        ]),
      ),
      for (var i = 0; i < items.length; i++) ...[
        SectionHeader('Thay đổi ${i + 1} · khớp với buổi nào?'),
        _ScoreTable(item: items[i], theta: _reconciler.theta),
        const SizedBox(height: 8),
        _BeforeAfter(item: items[i], after: after),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: applied ? null : () => _pickOther(data, items[i]),
            icon: const Icon(AppIcons.arrowUpDown, size: 18),
            label: Text(items[i].match == null ? 'Chọn buổi bị ảnh hưởng' : 'Không đúng môn? Chọn buổi khác'),
          ),
        ),
      ],
      for (final c in dayConflicts.where((c) => c.reason == 'travel'))
        FlowCard(
          tone: Tone.deadline,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Kịp di chuyển · B4', icon: LucideIcons.footprints, tone: Tone.deadline),
            const SizedBox(height: 6),
            Text(
                '${c.a.event.title} kết thúc ${hm(c.a.end)} ở ${c.a.location}. ${c.b.event.title} bắt đầu ${hm(c.b.start)} ở ${c.b.location}.',
                style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            CodeBox('${hm(c.b.start)} − ${hm(c.a.end)} = ${c.b.start.difference(c.a.end).inMinutes} phút  <  '
                'T ${c.needMin} + đệm 10 = ${(c.needMin ?? 0) + 10} phút'),
          ]),
        ),
      for (final c in dayConflicts.where((c) => c.reason == 'overlap'))
        NoteBox.text(
          'Sau khi đổi: ${c.a.event.title} ${hm(c.a.start)} trùng ${c.b.event.title} ${hm(c.b.start)}–${hm(c.b.end)}.',
          icon: AppIcons.triangleAlert,
          tone: Tone.alert,
          margin: const EdgeInsets.only(bottom: 10),
        ),
      const SectionHeader('Sẽ ghi vào máy'),
      CodeBox(xs.isEmpty
          ? 'Chưa có buổi nào được chọn'
          : 'event_exceptions\n${xs.map((x) => '(${_short(data, x.eventId)}, ${x.originalDate.year}-${two(x.originalDate.month)}-${two(x.originalDate.day)}, ${x.action}'
              '${x.newLocation == null ? '' : ', ${x.newLocation}'}${x.action == 'extra' && x.newStart != null ? ', ${hm(x.newStart!)}–${hm(x.newEnd ?? x.newStart!)}' : ''})').join('\n')}'),
      const SizedBox(height: 14),
      if (applied)
        OutlinedButton.icon(onPressed: _undo, icon: const Icon(AppIcons.undo2), label: const Text('Hoàn tác'))
      else
        ToneButton(
          label: xs.length == items.length
              ? 'Nhận cả ${xs.length} thay đổi'
              : 'Nhận ${xs.length}/${items.length} thay đổi',
          icon: AppIcons.checkCheck,
          expand: true,
          onPressed: xs.isEmpty ? null : _apply,
        ),
      const SizedBox(height: 8),
      Text('Không tự ghi đè: mọi thay đổi chỉ là dòng ngoại lệ, xoá được trong Chi tiết môn.',
          style: TextStyle(fontSize: 12, color: p.ink3), textAlign: TextAlign.center),
    ];
  }

  static String _short(AppData data, String id) {
    for (final e in data.events) {
      if (e.id == id) {
        final words = e.title.split(' ').where((w) => w.isNotEmpty);
        return words.map((w) => w.characters.first.toUpperCase()).join();
      }
    }
    return '?';
  }
}

bool _same(Occurrence a, Occurrence? b) => b != null && a.event.id == b.event.id && a.start == b.start;

class _ScoreTable extends StatelessWidget {
  const _ScoreTable({required this.item, required this.theta});
  final _Item item;
  final double theta;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    String f(double v) => v.toStringAsFixed(v == 0 || v == 1 ? 0 : 2).replaceAll('.', ',');
    final rows = item.scores.take(3).toList();
    if (rows.isEmpty) {
<<<<<<< Updated upstream
      return NoteBox.text('Không có buổi nào trong ±7 ngày để so.', icon: LucideIcons.circleQuestionMark, tone: Tone.deadline);
=======
      return NoteBox.text('Không có buổi nào trong ±7 ngày để so.',
          icon: AppIcons.circleQuestionMark, tone: Tone.deadline);
>>>>>>> Stashed changes
    }
    TextStyle head = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.ink2);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        decoration:
            BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        clipBehavior: Clip.antiAlias,
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(1),
            2: FlexColumnWidth(1),
            3: FlexColumnWidth(1),
            4: FlexColumnWidth(1.1)
          },
          children: [
            TableRow(children: [
              for (final h in ['Ứng viên (±7 ngày)', 'Tên', 'Ngày', 'Giờ', 'sim'])
                Padding(padding: const EdgeInsets.fromLTRB(8, 8, 4, 6), child: Text(h, style: head)),
            ]),
            for (final r in rows)
              TableRow(
                decoration: BoxDecoration(
                  color: _same(r.occurrence, item.match) ? p.soft(Tone.group) : null,
                  border: Border(top: BorderSide(color: p.line)),
                ),
                children: [
                  for (final v in [
                    '${r.occurrence.event.title} · ${weekdayName(r.occurrence.start).replaceFirst('Thứ ', 'T')} ${dm(r.occurrence.start)}',
                    f(r.cover),
                    f(r.sameDate),
                    f(r.overlap),
                    f(r.total),
                  ])
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
                      child: Text(v,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _same(r.occurrence, item.match) ? FontWeight.w600 : FontWeight.w400,
                            color: _same(r.occurrence, item.match) ? p.strong(Tone.group) : p.ink,
                          )),
                    ),
                ],
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
        child: Muted(
            'sim = 0,6·tên + 0,3·ngày + 0,1·giờ. Ngưỡng θ = ${theta.toStringAsFixed(1).replaceAll('.', ',')}.'
            '${item.match == null ? ' Chưa buổi nào đạt ngưỡng: hãy chọn tay.' : ''}',
            size: 12),
      ),
    ]);
  }
}

class _BeforeAfter extends StatelessWidget {
  const _BeforeAfter({required this.item, required this.after});
  final _Item item;
  final List<Occurrence> after;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final n = item.notice;
    final o = item.match;
    final (label, icon, tone) = switch (n.action) {
<<<<<<< Updated upstream
      ChangeAction.cancel => ('Nghỉ', LucideIcons.calendarX, Tone.alert),
      ChangeAction.extra => ('Học bù', LucideIcons.circlePlus, Tone.klass),
      ChangeAction.move => (
          n.newLocation != null ? 'Dời phòng' : 'Đổi giờ',
          LucideIcons.mapPin,
          Tone.suggest
        ),
=======
      ChangeAction.cancel => ('Nghỉ', AppIcons.calendarX, Tone.alert),
      ChangeAction.extra => ('Học bù', AppIcons.circlePlus, Tone.klass),
      ChangeAction.move => (n.newLocation != null ? 'Dời phòng' : 'Đổi giờ', AppIcons.mapPin, Tone.suggest),
>>>>>>> Stashed changes
    };
    if (o == null) {
      return FlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ToneChip(label, icon: icon, tone: tone),
          const SizedBox(height: 6),
          Muted('“${n.text.trim()}”'),
        ]),
      );
    }
    final title =
        '${o.event.title} · ${weekdayName(o.start).replaceFirst('Thứ ', 'T')} ${dm(o.start)} · ${hm(o.start)}–${hm(o.end)}';
    Widget body;
    switch (n.action) {
      case ChangeAction.cancel:
        body = Text(title,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, decoration: TextDecoration.lineThrough, color: p.ink3));
      case ChangeAction.move:
        final ns = n.newStart;
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: context.text.titleMedium),
          const SizedBox(height: 4),
          if (n.newLocation != null) ChangePair(before: o.location, after: n.newLocation!),
          if (ns != null) ...[
            const SizedBox(height: 4),
            ChangePair(before: hm(o.start), after: hm(ns)),
          ],
        ]);
      case ChangeAction.extra:
        final ns = n.newStart ?? n.date ?? o.start;
        final ne = n.newEnd ?? ns.add(o.end.difference(o.start));
        final clash = after.where((x) => x.event.id != o.event.id && x.start.isBefore(ne) && ns.isBefore(x.end));
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(o.event.title, style: context.text.titleMedium),
          const SizedBox(height: 4),
          Row(children: [
            Icon(AppIcons.circlePlus, size: 16, color: p.strong(Tone.klass)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                  'Học bù ${weekdayName(ns)} ${dm(ns)} · ${hm(ns)}–${hm(ne)}${n.newLocation == null ? '' : ' · ${n.newLocation}'}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
          ]),
          const SizedBox(height: 4),
          clash.isEmpty
              ? Row(children: [
                  Icon(AppIcons.circleCheck, size: 16, color: p.strong(Tone.group)),
                  const SizedBox(width: 6),
                  const Muted('Không trùng lịch nào khác.', size: 12),
                ])
              : Row(children: [
                  Icon(AppIcons.triangleAlert, size: 16, color: p.strong(Tone.alert)),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text('Trùng ${clash.first.event.title} ${hm(clash.first.start)}',
                          style: TextStyle(fontSize: 12, color: p.strong(Tone.alert)))),
                ]),
        ]);
    }
    return FlowCard(
      margin: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ToneChip(label, icon: icon, tone: tone),
          const Spacer(),
          Text('B1', style: TextStyle(fontSize: 12, color: p.ink3)),
        ]),
        const SizedBox(height: 6),
        body,
      ]),
    );
  }
}
