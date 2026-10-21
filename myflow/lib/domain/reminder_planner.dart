import 'models.dart';

class Reminder {
  const Reminder(this.title, this.body, this.at);
  final String title;
  final String body;
  final DateTime at;
}

/// Quyết định nhắc gì, lúc nào (D3). Dart thuần để kiểm thử được.
class ReminderPlanner {
  ReminderPlanner({
    this.classLeadMin = 30,
    int? shiftLeadMin,
    this.meetLeadMin = 45,
    this.classes = true,
    this.shifts = true,
    this.exams = false,
    this.meetings = true,
    this.deadlines = true,
    this.examLeadMin = 60,
  }) : shiftLeadMin = shiftLeadMin ?? classLeadMin;

  /// Nhắc trước buổi học bao nhiêu phút.
  final int classLeadMin;

  /// Nhắc trước ca làm bao nhiêu phút.
  final int shiftLeadMin;

  /// Nhắc trước buổi hẹn và sự kiện bao nhiêu phút.
  final int meetLeadMin;
  final bool classes;
  final bool shifts;

  /// Lịch thi: nhắc 1 ngày và [examLeadMin] phút trước.
  final bool exams;
  final bool meetings;

  /// Hạn nộp: nhắc 1 ngày và 3 giờ trước.
  final bool deadlines;
  final int examLeadMin;

  /// Đọc tuỳ chọn trong Cài đặt (mặc định bật).
  factory ReminderPlanner.fromSettings(Map<String, String> s) => ReminderPlanner(
        classLeadMin: 30,
        shiftLeadMin: 45,
        classes: s['rem_class'] != '0',
        shifts: s['rem_shift'] != '0',
        exams: s['rem_exam'] != '0',
        meetings: s['rem_meet'] != '0',
        deadlines: s['rem_deadline'] != '0',
      );

  /// Chỉ lấy mốc còn ở tương lai, sắp theo giờ.
  List<Reminder> plan(List<Occurrence> occ, DateTime now) {
    final out = <Reminder>[];
    void add(String title, String body, DateTime at) {
      if (at.isAfter(now)) out.add(Reminder(title, body, at));
    }

    for (final o in occ) {
      final kind = o.event.kind;
      final where = (o.location ?? '').isEmpty ? '' : ' tại ${o.location}';
      switch (kind) {
        case EventKind.exam:
          if (!exams) continue;
          add('Mai thi rồi', '${o.event.title}$where, ${_hm(o.start)}', o.start.subtract(const Duration(days: 1)));
          add('Thi sau $examLeadMin phút', '${o.event.title}$where', o.start.subtract(Duration(minutes: examLeadMin)));
        case EventKind.deadline:
          if (!deadlines) continue;
          add('Mai có hạn nộp', '${o.event.title}, hạn ${_hm(o.start)}', o.start.subtract(const Duration(days: 1)));
          add('Còn 3 giờ tới hạn', o.event.title, o.start.subtract(const Duration(hours: 3)));
        case EventKind.klass:
          if (!classes) continue;
          add('Buổi học sau $classLeadMin phút', '${o.event.title}$where',
              o.start.subtract(Duration(minutes: classLeadMin)));
        case EventKind.shift:
          if (!shifts) continue;
          add('Ca làm sau $shiftLeadMin phút', '${o.event.title}$where',
              o.start.subtract(Duration(minutes: shiftLeadMin)));
        case EventKind.meeting:
        case EventKind.event:
          if (!meetings || o.event.isPrivate) continue;
          add('${kind == EventKind.meeting ? 'Buổi hẹn' : 'Sự kiện'} sau $meetLeadMin phút', '${o.event.title}$where',
              o.start.subtract(Duration(minutes: meetLeadMin)));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  static String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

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
