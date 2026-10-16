import 'models.dart';

class Reminder {
  const Reminder(this.title, this.body, this.at);
  final String title;
  final String body;
  final DateTime at;
}

/// Quyết định nhắc gì, lúc nào (B3). Dart thuần để kiểm thử được.
class ReminderPlanner {
  ReminderPlanner({this.classLeadMin = 30});

  /// Nhắc trước buổi học/ca bao nhiêu phút.
  final int classLeadMin;

  /// Nhắc 30 phút trước buổi học/ca; 1 ngày và 3 giờ trước hạn. Chỉ lấy mốc còn ở tương lai.
  List<Reminder> plan(
      List<Occurrence> occ, List<TaskItem> tasks, DateTime now) {
    final out = <Reminder>[];
    for (final o in occ) {
      if (o.event.kind != EventKind.klass && o.event.kind != EventKind.shift) {
        continue;
      }
      final at = o.start.subtract(Duration(minutes: classLeadMin));
      if (!at.isAfter(now)) {
        continue;
      }
      final what = o.event.kind == EventKind.shift ? 'Ca làm' : 'Buổi học';
      final where = (o.location ?? '').isEmpty ? '' : ' tại ${o.location}';
      out.add(Reminder(
          '$what sau $classLeadMin phút', '${o.event.title}$where', at));
    }
    for (final t in tasks) {
      final due = t.due;
      if (t.done || due == null) {
        continue;
      }
      final day = due.subtract(const Duration(days: 1));
      if (day.isAfter(now)) {
        out.add(Reminder('Còn 1 ngày tới hạn', t.title, day));
      }
      final hours = due.subtract(const Duration(hours: 3));
      if (hours.isAfter(now)) {
        out.add(Reminder('Còn 3 giờ tới hạn', t.title, hours));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Khoá nhận diện một lần đổi phòng, để mỗi lần đổi chỉ báo một lần.
  static String? roomChangeKey(Occurrence o) {
    if (!o.changed || o.extra) return null;
    final loc = o.location ?? '';
    if (loc.isEmpty || loc == (o.event.location ?? '')) return null;
    return '${o.event.id}|${o.start.millisecondsSinceEpoch}|$loc';
  }

  /// Các buổi vừa bị đổi phòng mà chưa báo.
  List<Occurrence> newRoomChanges(
          List<Occurrence> occ, Set<String> alreadyNotified) =>
      [
        for (final o in occ)
          if (roomChangeKey(o) != null &&
              !alreadyNotified.contains(roomChangeKey(o)))
            o
      ];
}
