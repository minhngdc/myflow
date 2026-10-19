import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/time_utils.dart';
import '../../domain/models.dart';

/// Sửa nhanh một mục trước khi nhận. Với mục đổi lịch: chọn buổi bị ảnh hưởng.
/// TODO(TV2): thêm chọn ngày giờ bằng showDatePicker/showTimePicker.
Future<Extraction?> showEditExtractionDialog(BuildContext context, Extraction x, List<CalEvent> events) {
  final p = Map<String, dynamic>.from(x.payload);
  final title = TextEditingController(text: (p['title'] ?? p['event_title'] ?? '') as String);
  final location = TextEditingController(text: (p['location'] ?? p['new_location'] ?? '') as String);
  String? eventId = p['event_id'] as String?;
  DateTime? newStart = _dateFromMs(p['new_start'] ?? p['date']);
  DateTime? newEnd = _dateFromMs(p['new_end']);
  final suggestedIds = (p['suggested_event_ids'] as List?)?.whereType<String>().toSet() ?? const <String>{};
  final selectableEvents = suggestedIds.isEmpty ? events : events.where((e) => suggestedIds.contains(e.id)).toList();

  return showDialog<Extraction>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Sửa trước khi nhận'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (x.kind != 'change')
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Tên')),
              if (x.kind == 'change')
                Column(
                  children: [
                    InputDecorator(
                      decoration: const InputDecoration(labelText: 'Buổi bị ảnh hưởng'),
                      child: DropdownButton<String>(
                        value: eventId,
                        isExpanded: true,
                        underline: const SizedBox.shrink(),
                        items: selectableEvents
                            .map((e) => DropdownMenuItem(value: e.id, child: Text('${e.title} · ${weekdayName(e.start)}')))
                            .toList(),
                        onChanged: (v) => setState(() => eventId = v),
                      ),
                    ),
                    if (p['action'] != 'cancel')
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(p['action'] == 'extra' ? 'Ngày giờ học bù' : 'Ngày giờ mới'),
                        subtitle: Text(newStart == null ? 'Chưa có — chạm để chọn' : '${weekdayName(newStart!)} ${dm(newStart!)} · ${hm(newStart!)}'),
                        trailing: const Icon(LucideIcons.calendarPlus),
                        onTap: () async {
                          final base = newStart ?? DateTime.now();
                          final date = await showDatePicker(
                            context: ctx, initialDate: base,
                            firstDate: DateTime(2020), lastDate: DateTime(2100),
                          );
                          if (date == null || !ctx.mounted) return;
                          final time = await showTimePicker(
                            context: ctx, initialTime: TimeOfDay.fromDateTime(base),
                          );
                          if (time == null) return;
                          setState(() {
                            newStart = DateTime(date.year, date.month, date.day, time.hour, time.minute);
                            newEnd = newStart!.add(const Duration(minutes: 90));
                          });
                        },
                      ),
                  ],
                ),
              if (x.kind != 'task')
                TextField(controller: location, decoration: const InputDecoration(labelText: 'Phòng / địa điểm')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () {
              if (x.kind == 'change') {
                final id = eventId;
                if (id != null) {
                  CalEvent? ev;
                  for (final e in events) {
                    if (e.id == id) ev = e;
                  }
                  p['event_id'] = id;
                  p['event_title'] = ev?.title;
                  // Buổi gốc: ngày ghi trong thông báo, nếu không có thì buổi gần nhất của môn.
                  p['original'] ??= p['date'] ?? ev?.start.millisecondsSinceEpoch;
                  final orig = p['original'];
                  if (orig is int) {
                    final d = DateTime.fromMillisecondsSinceEpoch(orig);
                    p['original'] = DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
                  }
                }
                p['new_location'] = location.text.trim().isEmpty ? null : location.text.trim();
                p['new_start'] = newStart?.millisecondsSinceEpoch;
                p['new_end'] = newEnd?.millisecondsSinceEpoch;
              } else {
                p['title'] = title.text.trim();
                if (x.kind == 'event') p['location'] = location.text.trim().isEmpty ? null : location.text.trim();
              }
              Navigator.pop(ctx, x.withPayload(p));
            },
            child: const Text('Lưu và nhận'),
          ),
        ],
      ),
    ),
  );
}

DateTime? _dateFromMs(Object? value) =>
    value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
