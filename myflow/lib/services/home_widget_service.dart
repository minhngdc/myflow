import 'dart:io';

import 'package:home_widget/home_widget.dart';

import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/conflict_detector.dart';
import '../domain/models.dart';

/// Nội dung widget màn hình chính (F5): lớp hoặc ca kế tiếp kèm phòng mới nếu vừa đổi.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.label,
    required this.title,
    required this.time,
    this.room,
    this.oldRoom,
    this.deadline,
    this.alert,
  });
  final String label;
  final String title;
  final String time;
  final String? room;
  final String? oldRoom;
  final String? deadline;
  final String? alert;

  static WidgetSnapshot build(AppData data, DateTime now) {
    final today = dateOnly(now);
    final occ =
        data.occurrences(now, addDays(today, 7)).where((o) => o.end.isAfter(now) && !o.event.isPrivate).toList();
    Occurrence? next;
    for (final o in occ) {
      if (o.event.kind == EventKind.klass || o.event.kind == EventKind.shift || o.event.kind == EventKind.exam) {
        next = o;
        break;
      }
    }
    next ??= occ.isEmpty ? null : occ.first;
    TaskItem? due;
    for (final t in data.myTasks) {
      if (!t.done && t.due != null && t.due!.isAfter(now) && (due == null || t.due!.isBefore(due.due!))) due = t;
    }
    final clashes =
        ConflictDetector().find(data.occurrences(now, addDays(today, 7))).where((c) => c.reason == 'overlap');
    final c = clashes.isEmpty ? null : clashes.first;
    String when(DateTime d) => sameDay(d, now) ? hm(d) : '${weekdayName(d).replaceFirst('Thứ ', 'T')} ${hm(d)}';
    if (next == null) {
      return WidgetSnapshot(
        label: 'MyFlow',
        title: due?.title ?? 'Không có lịch sắp tới',
        time: due == null ? '' : 'Hạn ${when(due.due!)}',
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
      deadline: due == null ? null : '${due.title} · ${when(due.due!)}',
      alert: c == null ? null : '${weekdayName(c.a.start)}: ${c.a.event.title} trùng ${c.b.event.title}',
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
      await HomeWidget.updateWidget(qualifiedAndroidName: androidProvider);
    } catch (_) {
      // Widget là phần nên làm; lỗi ở đây không được làm hỏng app.
    }
  }
}
