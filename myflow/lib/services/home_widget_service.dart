import 'dart:io';

import 'package:home_widget/home_widget.dart';

import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/conflict_detector.dart';
import '../domain/models.dart';

/// Nội dung widget màn hình chính (N4): lớp hoặc ca kế tiếp kèm phòng mới nếu vừa đổi, hạn gần nhất, đếm ngược.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.label,
    required this.title,
    required this.time,
    this.room,
    this.oldRoom,
    this.deadline,
    this.alert,
    this.countdown,
  });
  final String label;
  final String title;
  final String time;
  final String? room;
  final String? oldRoom;
  final String? deadline;
  final String? alert;

  /// "Còn 3 ngày · Sinh nhật Hằng".
  final String? countdown;

  static WidgetSnapshot build(AppData data, DateTime now) {
    final today = dateOnly(now);
    final occ = data
        .occurrences(now, addDays(today, 7))
        .where((o) => o.end.isAfter(now) && !o.event.isPrivate && o.event.blocksTime)
        .toList();
    Occurrence? next;
    for (final o in occ) {
      if (o.event.kind == EventKind.klass || o.event.kind == EventKind.shift || o.event.kind == EventKind.exam) {
        next = o;
        break;
      }
    }
    next ??= occ.isEmpty ? null : occ.first;
    final dues = data.deadlines(now, addDays(today, 14)).where((o) => o.start.isAfter(now)).toList();
    final due = dues.isEmpty ? null : dues.first;
    final clashes = ConflictDetector().find(data.occurrences(now, addDays(today, 7)));
    final cd = data.nextCountdown(now);
    final countdown = cd == null ? null : '${untilText(cd.start.difference(now).inMinutes)} · ${cd.event.title}';
    final c = clashes.isEmpty ? null : clashes.first;
    String when(DateTime d) => sameDay(d, now) ? hm(d) : '${weekdayName(d).replaceFirst('Thứ ', 'T')} ${hm(d)}';
    if (next == null) {
      return WidgetSnapshot(
        label: 'MyFlow',
        title: due?.event.title ?? 'Không có lịch sắp tới',
        time: due == null ? '' : 'Hạn ${when(due.start)}',
        countdown: countdown,
      );
    }
    final kindLabel = switch (next.event.kind) {
      EventKind.shift => 'Ca kế tiếp',
      EventKind.exam => 'Lịch thi',
      EventKind.klass => 'Lớp kế tiếp',
      _ => 'Sắp tới',
    };
    final moved = next.changed && (next.location ?? '') != (next.event.location ?? '');
    return WidgetSnapshot(
      label: 'MyFlow · $kindLabel',
      title: next.event.title,
      time: when(next.start),
      room: next.location,
      oldRoom: moved ? next.event.location : null,
      deadline: due == null ? null : '${due.event.title} · ${when(due.start)}',
      alert: c == null ? null : '${weekdayName(c.a.start)}: ${c.a.event.title} trùng ${c.b.event.title}',
      countdown: countdown,
    );
  }
}

class HomeWidgetService {
  static const androidProvider = 'vn.myflow.myflow.MyFlowWidgetProvider';

  /// Ghi dữ liệu cho widget sau mỗi lần dữ liệu đổi; widget chỉ đọc.
  static Future<void> update(AppData data, {DateTime? now}) async {
    if (!Platform.isAndroid) return;
    final s = WidgetSnapshot.build(data, now ?? DateTime.now());
    try {
      await HomeWidget.saveWidgetData<String>('mf_label', s.label);
      await HomeWidget.saveWidgetData<String>('mf_title', s.title);
      await HomeWidget.saveWidgetData<String>('mf_time', s.time);
      await HomeWidget.saveWidgetData<String>('mf_room', s.room ?? '');
      await HomeWidget.saveWidgetData<String>('mf_old_room', s.oldRoom ?? '');
      await HomeWidget.saveWidgetData<String>('mf_deadline', s.deadline ?? '');
      await HomeWidget.saveWidgetData<String>('mf_alert', s.alert ?? '');
      await HomeWidget.saveWidgetData<String>('mf_countdown', s.countdown ?? '');
      await HomeWidget.updateWidget(qualifiedAndroidName: androidProvider);
    } catch (_) {
      // Widget thuộc phần nên làm; lỗi ở đây không được làm hỏng app.
    }
  }
}
