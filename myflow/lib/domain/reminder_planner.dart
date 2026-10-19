import 'models.dart';

class Reminder {
  const Reminder(this.title, this.body, this.at);
  final String title;
  final String body;
  final DateTime at;
}

/// Quyết định nhắc gì, lúc nào (B3). Dart thuần để kiểm thử được.
class ReminderPlanner {
  ReminderPlanner({
    this.classLeadMin = 30,
    int? shiftLeadMin,
    this.classes = true,
    this.shifts = true,
    this.exams = false,
    this.deadlines = true,
    this.examLeadMin = 60,
  }) : shiftLeadMin = shiftLeadMin ?? classLeadMin;

  /// Nhắc trước buổi học bao nhiêu phút.
  final int classLeadMin;

  /// Nhắc trước ca làm bao nhiêu phút.
  final int shiftLeadMin;
  final bool classes;
  final bool shifts;

  /// Lịch thi: nhắc 1 ngày và [examLeadMin] phút trước.
  final bool exams;
  final bool deadlines;
  final int examLeadMin;

  /// Đọc tuỳ chọn trong Cài đặt ('rem_class', 'rem_exam', 'rem_shift'; mặc định bật).
  factory ReminderPlanner.fromSettings(Map<String, String> s) => ReminderPlanner(
        classLeadMin: 30,
        shiftLeadMin: 45,
        classes: s['rem_class'] != '0',
        shifts: s['rem_shift'] != '0',
        exams: s['rem_exam'] != '0',
        deadlines: s['rem_task'] != '0',
      );

  /// Nhắc 30 phút trước buổi học/ca; 1 ngày và 3 giờ trước hạn. Chỉ lấy mốc còn ở tương lai.
  List<Reminder> plan(List<Occurrence> occ, List<TaskItem> tasks, DateTime now) {
    final out = <Reminder>[];
    for (final o in occ) {
      final kind = o.event.kind;
      final where = (o.location ?? '').isEmpty ? '' : ' tại ${o.location}';
      if (kind == EventKind.exam) {
        if (!exams) continue;
        final day = o.start.subtract(const Duration(days: 1));
        if (day.isAfter(now)) out.add(Reminder('Còn 1 ngày tới giờ thi', '${o.event.title}$where', day));
        final soon = o.start.subtract(Duration(minutes: examLeadMin));
        if (soon.isAfter(now)) out.add(Reminder('Thi sau $examLeadMin phút', '${o.event.title}$where', soon));
        continue;
      }
      if (kind != EventKind.klass && kind != EventKind.shift) {
        continue;
      }
      if (kind == EventKind.klass && !classes) continue;
      if (kind == EventKind.shift && !shifts) continue;
      final lead = kind == EventKind.shift ? shiftLeadMin : classLeadMin;
      final at = o.start.subtract(Duration(minutes: lead));
      if (!at.isAfter(now)) {
        continue;
      }
      final what = kind == EventKind.shift ? 'Ca làm' : 'Buổi học';
      out.add(Reminder('$what sau $lead phút', '${o.event.title}$where', at));
    }
    for (final t in deadlines ? tasks : const <TaskItem>[]) {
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
  List<Occurrence> newRoomChanges(List<Occurrence> occ, Set<String> alreadyNotified) => [
        for (final o in occ)
          if (roomChangeKey(o) != null && !alreadyNotified.contains(roomChangeKey(o))) o
      ];
}
