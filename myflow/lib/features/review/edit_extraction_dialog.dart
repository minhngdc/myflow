import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../domain/period_table.dart';
import '../widgets/ui.dart';

/// Sửa một mục trước khi nhận (vuốt lên, V4). Lần sửa quay lại cập nhật trọng số phân loại.
Future<Extraction?> showEditExtractionDialog(
    BuildContext context, Extraction x, List<CalEvent> events,
    {PeriodTable? periods}) {
  return showModalBottomSheet<Extraction>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _EditSheet(
        x: x, events: events, periods: periods ?? PeriodTable.defaults()),
  );
}

/// Loại mục trong hộp Sửa. [task] là hạn nộp: một mốc trên lịch, không chiếm giờ.
enum _Kind { klass, exam, shift, event, meeting, task }

String _kindLabel(_Kind k) => switch (k) {
      _Kind.klass => 'Buổi học',
      _Kind.exam => 'Lịch thi',
      _Kind.shift => 'Ca làm',
      _Kind.event => 'Sự kiện',
      _Kind.meeting => 'Buổi hẹn',
      _Kind.task => 'Hạn nộp',
    };

class _EditSheet extends StatefulWidget {
  const _EditSheet(
      {required this.x, required this.events, required this.periods});
  final Extraction x;
  final List<CalEvent> events;
  final PeriodTable periods;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final Map<String, dynamic> p =
      Map<String, dynamic>.from(widget.x.payload);
  late final TextEditingController _title = TextEditingController(
      text: (p['title'] ?? p['event_title'] ?? '') as String);
  late final TextEditingController _room = TextEditingController(
      text: (p['location'] ?? p['new_location'] ?? '') as String);
  late _Kind _kind;
  late bool _weekly;
  DateTime? _start;
  DateTime? _end;
  String? _eventId;

  bool get _isChange => widget.x.kind == 'change';

  static DateTime? _ms(Object? v) =>
      v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;

  @override
  void initState() {
    super.initState();
    _kind = switch (eventKindFrom(p['kind'] as String?)) {
      EventKind.klass => _Kind.klass,
      EventKind.exam => _Kind.exam,
      EventKind.shift => _Kind.shift,
      EventKind.meeting => _Kind.meeting,
      EventKind.event || EventKind.trip => _Kind.event,
      EventKind.deadline => _Kind.task,
    };
    _start = _ms(p['start'] ?? p['new_start'] ?? p['date']);
    _end = _ms(p['end'] ?? p['new_end']);
    _weekly = p['weekly'] == true;
    _eventId = p['event_id'] as String?;
  }

  @override
  void dispose() {
    _title.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final base = _start ?? DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: base,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100));
    if (d == null) return;
    setState(() {
      final dur = (_start != null && _end != null)
          ? _end!.difference(_start!)
          : const Duration(minutes: 90);
      _start = DateTime(d.year, d.month, d.day, base.hour, base.minute);
      _end = _start!.add(dur);
    });
  }

  Future<void> _pickTime(bool start) async {
    final base = (start ? _start : _end) ?? DateTime.now();
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null) return;
    setState(() {
      final day = _start ?? DateTime.now();
      final v = DateTime(day.year, day.month, day.day, t.hour, t.minute);
      if (start) {
        final dur = (_start != null && _end != null)
            ? _end!.difference(_start!)
            : const Duration(minutes: 90);
        _start = v;
        _end = v.add(dur);
      } else {
        _end = v;
      }
    });
  }

  void _setWeekday(int wd) {
    final s = _start ?? DateTime.now();
    final monday = startOfWeek(s);
    final day = addDays(monday, wd - 1);
    final dur = (_start != null && _end != null)
        ? _end!.difference(_start!)
        : const Duration(minutes: 140);
    setState(() {
      _start = DateTime(day.year, day.month, day.day, s.hour, s.minute);
      _end = _start!.add(dur);
    });
  }

  void _setPeriods(int a, int b) {
    final s = widget.periods.startOf(a);
    final e = widget.periods.endOf(b);
    if (s == null || e == null) return;
    final day = _start ?? DateTime.now();
    setState(() {
      _start = DateTime(day.year, day.month, day.day, s ~/ 60, s % 60);
      _end = DateTime(day.year, day.month, day.day, e ~/ 60, e % 60);
    });
  }

  /// Các khối tiết thường gặp: 1–3, 4–6, 7–9, 10–12, 13–15.
  List<(int, int)> get _blocks {
    final n = widget.periods.periods.length;
    return [for (var a = 1; a + 2 <= n; a += 3) (a, a + 2)];
  }

  (int, int)? get _currentBlock {
    final s = _start;
    final e = _end;
    if (s == null || e == null) return null;
    for (final b in _blocks) {
      if (widget.periods.startOf(b.$1) == s.hour * 60 + s.minute &&
          widget.periods.endOf(b.$2) == e.hour * 60 + e.minute) {
        return b;
      }
    }
    return null;
  }

  void _save() {
    if (_isChange) {
      final id = _eventId;
      if (id != null) {
        CalEvent? ev;
        for (final e in widget.events) {
          if (e.id == id) ev = e;
        }
        p['event_id'] = id;
        p['event_title'] = ev?.title;
        // Buổi gốc: ngày ghi trong thông báo, không có thì buổi kế tiếp của môn.
        var orig = _ms(p['original'] ?? p['date']);
        if (orig == null && ev != null) {
          var s = ev.start;
          final now = DateTime.now();
          while (ev.weekly && s.isBefore(now)) {
            s = addDays(s, 7);
          }
          orig = s;
        }
        if (orig != null) p['original'] = dateOnly(orig).millisecondsSinceEpoch;
        p['old_location'] ??= ev?.location;
      }
      p['new_location'] =
          _room.text.trim().isEmpty ? null : _room.text.trim().toUpperCase();
      p['new_start'] = _start?.millisecondsSinceEpoch;
      p['new_end'] = _end?.millisecondsSinceEpoch;
      p.remove('ask');
      p.remove('requires_date_confirmation');
      Navigator.pop(context, widget.x.withPayload(p));
      return;
    }
    final title = _title.text.trim().isEmpty ? 'Không tên' : _title.text.trim();
    p.remove('ask');
    p.remove('requires_date_confirmation');
    if (_kind == _Kind.task) {
      final due = _start ?? DateTime.now();
      final out = <String, dynamic>{
        ...p,
        'kind': EventKind.deadline.name,
        'title': title,
        'location': null,
        'start': due.millisecondsSinceEpoch,
        'end': due.millisecondsSinceEpoch,
        'weekly': false,
      };
      Navigator.pop(context, _copy(widget.x, 'event', out));
      return;
    }
    final start = _start ?? DateTime.now();
    final end = (_end != null && _end!.isAfter(start))
        ? _end!
        : start.add(const Duration(minutes: 90));
    final out = <String, dynamic>{
      ...p,
      'kind': switch (_kind) {
        _Kind.klass => EventKind.klass.name,
        _Kind.exam => EventKind.exam.name,
        _Kind.shift => EventKind.shift.name,
        _Kind.meeting => EventKind.meeting.name,
        _ => EventKind.event.name,
      },
      'title': title,
      'location': _room.text.trim().isEmpty ? null : _room.text.trim(),
      'start': start.millisecondsSinceEpoch,
      'end': end.millisecondsSinceEpoch,
      'weekly': _weekly,
      if (_weekly && p['until'] == null)
        'until': start.add(const Duration(days: 7 * 15)).millisecondsSinceEpoch,
    };
    out.remove('due');
    out.remove('estimate');
    Navigator.pop(context, _copy(widget.x, 'event', out));
  }

  static Extraction _copy(
          Extraction x, String kind, Map<String, dynamic> payload) =>
      Extraction(
        id: x.id,
        sourceId: x.sourceId,
        kind: kind,
        payload: payload,
        confidence: 1,
        state: x.state,
        createdAt: x.createdAt,
      );

  @override
  Widget build(BuildContext context) {
    final p0 = context.flow;
    final suggested =
        (p['suggested_event_ids'] as List?)?.whereType<String>().toSet() ??
            const <String>{};
    final selectable = suggested.isEmpty
        ? widget.events
            .where(
                (e) => e.kind == EventKind.klass || e.kind == EventKind.shift)
            .toList()
        : widget.events.where((e) => suggested.contains(e.id)).toList();
    final s = _start;
    final e = _end;
    final block = _currentBlock;
    return Padding(
      padding: EdgeInsets.only(
          left: 20,
          right: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_isChange ? 'Sửa thay đổi' : 'Sửa “${_title.text}”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleLarge),
              const SizedBox(height: 12),
              if (_isChange) ...[
                DropdownButtonFormField<String>(
                  initialValue: selectable.any((ev) => ev.id == _eventId)
                      ? _eventId
                      : null,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Buổi bị ảnh hưởng'),
                  items: [
                    for (final ev in selectable)
                      DropdownMenuItem(
                          value: ev.id,
                          child: Text(
                              '${ev.title} · ${weekdayName(ev.start)} ${hm(ev.start)}')),
                  ],
                  onChanged: (v) => setState(() => _eventId = v),
                ),
                const SizedBox(height: 12),
              ] else ...[
                DropdownButtonFormField<_Kind>(
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Loại'),
                  items: [
                    for (final k in _Kind.values)
                      DropdownMenuItem(value: k, child: Text(_kindLabel(k)))
                  ],
                  onChanged: (v) => setState(() {
                    _kind = v ?? _kind;
                    if (_kind != _Kind.klass) _weekly = false;
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Tên'),
                    onChanged: (_) => setState(() {})),
                const SizedBox(height: 12),
              ],
              if (_kind == _Kind.klass && !_isChange)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _weekly,
                  onChanged: (v) => setState(() => _weekly = v),
                  title: const Text('Lặp hằng tuần'),
                ),
              if (_weekly && !_isChange) ...[
                DropdownButtonFormField<int>(
                  initialValue: s?.weekday,
                  decoration: const InputDecoration(labelText: 'Thứ'),
                  items: [
                    for (var i = 1; i <= 7; i++)
                      DropdownMenuItem(
                          value: i, child: Text(weekdayNames[i - 1]))
                  ],
                  onChanged: (v) {
                    if (v != null) _setWeekday(v);
                  },
                ),
                const SizedBox(height: 12),
                Text('Tiết',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p0.ink2)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final b in _blocks)
                    PillButton(
                        label: '${b.$1}–${b.$2}',
                        selected: block == b,
                        onTap: () => _setPeriods(b.$1, b.$2)),
                ]),
                const SizedBox(height: 12),
              ] else if (_kind != _Kind.task || !_isChange) ...[
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(LucideIcons.calendar, size: 18),
                  label: Text(s == null
                      ? (_kind == _Kind.task ? 'Chọn hạn' : 'Chọn ngày')
                      : '${weekdayName(s)} ${dmy(s)}'),
                ),
                const SizedBox(height: 8),
              ],
              if (_kind == _Kind.task && !_isChange)
                OutlinedButton.icon(
                  onPressed: () => _pickTime(true),
                  icon: const Icon(LucideIcons.clock, size: 18),
                  label: Text(s == null ? 'Giờ hạn' : 'Hạn lúc ${hm(s)}'),
                )
              else if (!(_isChange && p['action'] == 'cancel'))
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickTime(true),
                      child: Text(s == null ? 'Bắt đầu' : 'Bắt đầu ${hm(s)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickTime(false),
                      child: Text(e == null ? 'Kết thúc' : 'Kết thúc ${hm(e)}'),
                    ),
                  ),
                ]),
              const SizedBox(height: 12),
              if (!(_isChange && p['action'] == 'cancel') &&
                  _kind != _Kind.task)
                TextField(
                  controller: _room,
                  decoration: InputDecoration(
                      labelText: _isChange
                          ? 'Phòng mới'
                          : (_kind == _Kind.shift
                              ? 'Chi nhánh'
                              : 'Phòng / địa điểm')),
                ),
              const SizedBox(height: 16),
              ToneButton(
                  label: 'Lưu và nhận',
                  icon: LucideIcons.check,
                  expand: true,
                  onPressed: _save),
              const SizedBox(height: 6),
              const Muted(
                  'Lần sửa của bạn giúp app phân loại ảnh sau đúng hơn.',
                  size: 12),
            ]),
      ),
    );
  }
}
