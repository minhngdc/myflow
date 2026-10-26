import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/lunar_calendar.dart';
import '../../domain/models.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
import 'event_actions.dart';

/// Loại lịch người dùng chọn được: chỉ là màu và nhãn, không sinh màn riêng (V14 mục 4.1).
const editableKinds = [
  EventKind.event,
  EventKind.shift,
  EventKind.klass,
  EventKind.exam,
  EventKind.meeting,
  EventKind.trip,
];

/// Nhãn loại lịch trong biểu mẫu (cách gọi chung cho mọi người, không chỉ sinh viên).
String editableKindLabel(EventKind k) => switch (k) {
      EventKind.event => 'Cá nhân',
      EventKind.shift => 'Công việc, ca làm',
      EventKind.klass => 'Học tập',
      EventKind.exam => 'Thi, kiểm tra',
      EventKind.meeting => 'Nhóm',
      EventKind.trip => 'Chuyến đi',
      EventKind.deadline => 'Hạn',
    };

/// Lựa chọn nhắc trước (phút); null là theo mặc định của loại lịch, -1 là không nhắc.
const reminderChoices = <int?, String>{
  null: 'Theo mặc định',
  -1: 'Không nhắc',
  0: 'Đúng giờ',
  5: '5 phút trước',
  15: '15 phút trước',
  30: '30 phút trước',
  60: '1 giờ trước',
  1440: '1 ngày trước',
};

/// Biểu mẫu đầy đủ: tạo mới, sửa từ chi tiết, hoặc tiếp tục từ hộp tạo nhanh ([draft], giữ nguyên dữ liệu đã nhập).
/// Sự kiện lặp: hỏi phạm vi một lần / từ lần này / cả chuỗi khi lưu.
class EventEditorScreen extends ConsumerStatefulWidget {
  const EventEditorScreen({super.key, this.event, this.occStart, this.occEnd, this.draft});

  /// Sự kiện đang sửa (null là tạo mới).
  final CalEvent? event;

  /// Lần đang sửa của sự kiện lặp.
  final DateTime? occStart;
  final DateTime? occEnd;
  final CalEvent? draft;

  @override
  ConsumerState<EventEditorScreen> createState() => _EventEditorScreenState();
}

class _EventEditorScreenState extends ConsumerState<EventEditorScreen> {
  late final CalEvent _base;
  late final TextEditingController _title;
  late final TextEditingController _place;
  late final TextEditingController _notes;
  late EventKind _kind;
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late Repeat _repeat;
  late bool _lunar;
  late int? _reminder;
  late bool _countdown;
  late bool _private;
  String? _error;

  bool get _editing => widget.event != null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final s0 = DateTime(now.year, now.month, now.day, now.hour + 1);
    _base = widget.event ??
        widget.draft ??
        CalEvent(id: newId(), kind: EventKind.event, title: '', start: s0, end: s0.add(const Duration(hours: 1)));
    _title = TextEditingController(text: _base.title);
    _place = TextEditingController(text: _base.location ?? '');
    _notes = TextEditingController(text: _base.notes ?? '');
    _kind = _base.kind == EventKind.deadline ? EventKind.event : _base.kind;
    _start = widget.occStart ?? _base.start;
    _end = widget.occEnd ?? _base.end;
    _allDay = _base.allDay;
    // Cả ngày lưu kết thúc là 0:00 ngày hôm sau; biểu mẫu hiện ngày cuối cùng (tính cả ngày đó).
    if (_allDay && _end.isAfter(_start)) _end = _end.subtract(const Duration(days: 1));
    _repeat = _base.repeat;
    _lunar = _base.lunar;
    _reminder = _base.reminderMin;
    _countdown = _base.pinned;
    _private = _base.isPrivate;
  }

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool start) async {
    final cur = start ? _start : _end;
    final d =
        await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null) return;
    setState(() {
      final next = DateTime(d.year, d.month, d.day, cur.hour, cur.minute);
      if (start) {
        final len = _end.difference(_start);
        _start = next;
        _end = next.add(len.isNegative ? const Duration(hours: 1) : len);
      } else {
        _end = next;
      }
      _error = null;
    });
  }

  Future<void> _pickTime(bool start) async {
    final cur = start ? _start : _end;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() {
      final next = DateTime(cur.year, cur.month, cur.day, t.hour, t.minute);
      if (start) {
        final len = _end.difference(_start);
        _start = next;
        _end = next.add(len.isNegative ? const Duration(hours: 1) : len);
      } else {
        // Kết thúc sớm hơn bắt đầu trong cùng ngày: hiểu là qua đêm, sang ngày hôm sau.
        _end = !next.isAfter(_start) && sameDay(next, _start) ? next.add(const Duration(days: 1)) : next;
      }
      _error = null;
    });
  }

  CalEvent _build() {
    var s = _start;
    var e = _end;
    if (_allDay) {
      s = dateOnly(_start);
      e = dateOnly(_end).add(const Duration(days: 1));
    }
    final place = _place.text.trim();
    final notes = _notes.text.trim();
    return CalEvent(
      id: _base.id,
      kind: _kind,
      title: _title.text.trim(),
      location: place.isEmpty ? null : place,
      start: s,
      end: e,
      repeat: _lunar ? Repeat.none : _repeat,
      until: _base.until,
      sourceId: _base.sourceId,
      teamId: _base.teamId,
      isPrivate: _private,
      lunar: _lunar,
      pinned: _countdown,
      place: _base.place,
      notes: notes.isEmpty ? null : notes,
      allDay: _allDay,
      reminderMin: _reminder,
    );
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Hãy nhập tên sự kiện.');
      return;
    }
    if (!_allDay && !_end.isAfter(_start)) {
      setState(() => _error = 'Giờ kết thúc phải sau giờ bắt đầu.');
      return;
    }
    if (_allDay && dateOnly(_end).isBefore(dateOnly(_start))) {
      setState(() => _error = 'Ngày kết thúc phải từ ngày bắt đầu trở đi.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final ev = _build();
    final original = widget.event;
    if (original == null) {
      nav.pop();
      await createEvent(ref, messenger, ev);
      return;
    }
    var scope = EditScope.all;
    final occ = widget.occStart ?? original.start;
    if (original.recurring) {
      final s = await askScope(context, verb: 'Sửa', occStart: occ);
      if (s == null) return;
      scope = s;
    }
    nav.pop();
    await saveEventEdit(ref, messenger, original: original, occStart: occ, updated: ev, scope: scope);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget pickBtn(String label, VoidCallback onTap) => Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
                foregroundColor: p.ink,
                side: BorderSide(color: p.line),
                padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: onTap,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        );
    Widget whenRow(String label, DateTime d, bool start) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 74, child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink2))),
            pickBtn('${shortWeekday(d)} ${dmy(d)}', () => _pickDate(start)),
            if (!_allDay) ...[
              const SizedBox(width: 8),
              SizedBox(width: 92, child: Row(children: [pickBtn(hm(d), () => _pickTime(start))])),
            ],
          ]),
        );
    final lunarLabel = LunarCalendar.label(LunarCalendar.fromSolar(_start));
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Sửa sự kiện' : 'Sự kiện mới'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(onPressed: _save, child: const Text('Lưu')),
          ),
        ],
      ),
      body: FlowList(bottom: 40, children: [
        TextField(
          controller: _title,
          autofocus: !_editing && _base.title.isEmpty,
          maxLength: 110,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(labelText: 'Tên sự kiện', hintText: 'Họp tuần, sinh nhật, khám bệnh…'),
          onChanged: (_) => _error == null ? null : setState(() => _error = null),
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in editableKinds)
            ChoiceChip(
              avatar: Icon(kindIcon(k), size: 16, color: p.strong(kindTone(k))),
              label: Text(editableKindLabel(k)),
              selected: _kind == k,
              selectedColor: p.soft(kindTone(k)),
              onSelected: (_) => setState(() => _kind = k),
            ),
        ]),
        const SectionHeader('Thời gian'),
        FlowCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allDay,
              title: const Text('Cả ngày', style: TextStyle(fontWeight: FontWeight.w700)),
              onChanged: (v) => setState(() => _allDay = v),
            ),
            whenRow('Bắt đầu', _start, true),
            whenRow('Kết thúc', _end, false),
            DropdownButtonFormField<String>(
              initialValue: _lunar ? 'lunar' : _repeat.name,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Lặp lại', prefixIcon: Icon(LucideIcons.repeat, size: 18)),
              items: [
                for (final r in Repeat.values) DropdownMenuItem(value: r.name, child: Text(repeatLabels[r]!)),
                DropdownMenuItem(value: 'lunar', child: Text('Hằng năm theo âm lịch ($lunarLabel)')),
              ],
              onChanged: (v) => setState(() {
                _lunar = v == 'lunar';
                _repeat = _lunar ? Repeat.none : repeatFrom(v);
              }),
            ),
            const SizedBox(height: 10),
          ]),
        ),
        const SectionHeader('Chi tiết'),
        TextField(
          controller: _place,
          decoration: const InputDecoration(
              labelText: 'Địa điểm hoặc link họp', prefixIcon: Icon(LucideIcons.mapPin, size: 18)),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int?>(
          initialValue: reminderChoices.containsKey(_reminder) ? _reminder : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nhắc', prefixIcon: Icon(LucideIcons.bell, size: 18)),
          items: [for (final e in reminderChoices.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _reminder = v),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notes,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Ghi chú', alignLabelWithHint: true),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _countdown,
          secondary: LeadIcon(LucideIcons.timer, tone: Tone.deadline, size: 36),
          title: const Text('Đếm ngược · dịp đặc biệt', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Hiện số ngày còn lại ở Hôm nay, Chi tiết và Túi sự kiện'),
          onChanged: (v) => setState(() => _countdown = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _private,
          secondary: LeadIcon(LucideIcons.lock, size: 36),
          title: const Text('Riêng tư', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Ẩn tên trên thẻ chia sẻ; nhóm chỉ thấy là giờ bận'),
          onChanged: (v) => setState(() => _private = v),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(LucideIcons.circleAlert, size: 17, color: p.strong(Tone.alert)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(_error!, style: TextStyle(color: p.strong(Tone.alert), fontWeight: FontWeight.w700))),
            ]),
          ),
        const SizedBox(height: 16),
        ToneButton(label: _editing ? 'Lưu thay đổi' : 'Thêm vào lịch', icon: LucideIcons.check, onPressed: _save),
      ]),
    );
  }
}
