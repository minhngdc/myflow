import 'models.dart';
import 'tasks.dart';

class Reminder {
  const Reminder(this.title, this.body, this.at, {this.insistent = false});
  final String title;
  final String body;
  final DateTime at;

  /// Nhắc kiên trì (D3): chuông lặp đến khi bấm "Đã thấy". Chỉ dùng cho giờ thi và ca làm.
  final bool insistent;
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
    this.insist = false,
    this.briefAt,
  }) : shiftLeadMin = shiftLeadMin ?? classLeadMin;

  /// Nhắc kiên trì cho giờ thi và ca làm (mặc định bật, tắt được).
  final bool insist;

  /// Bản tin sáng: phút trong ngày (7:00 = 420); null là tắt (mặc định tắt).
  final int? briefAt;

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
        insist: s['rem_insist'] != '0',
        briefAt: s['brief'] == '1' ? (int.tryParse(s['brief_at'] ?? '') ?? 7 * 60) : null,
      );

  /// Chỉ lấy mốc còn ở tương lai, sắp theo giờ.
  List<Reminder> plan(List<Occurrence> occ, DateTime now) {
    final out = <Reminder>[];
    void add(String title, String body, DateTime at) {
      if (at.isAfter(now)) out.add(Reminder(title, body, at));
    }

    void addInsist(String title, String body, DateTime at) {
      if (at.isAfter(now)) out.add(Reminder(title, body, at, insistent: insist));
    }

    for (final o in occ) {
      final kind = o.event.kind;
      final where = (o.location ?? '').isEmpty ? '' : ' tại ${o.location}';
      // Nhắc người dùng tự đặt cho sự kiện này (V14 mục 4.1) thay cho mặc định theo loại; âm là không nhắc.
      final custom = o.event.reminderMin;
      if (custom != null) {
        if (custom >= 0) {
          final lead = custom == 0 ? 'Bắt đầu ngay' : 'Sau ${_lead(custom)}';
          add('$lead: ${o.event.title}', '${_hm(o.start)}$where', o.start.subtract(Duration(minutes: custom)));
        }
        continue;
      }
      switch (kind) {
        case EventKind.exam:
          if (!exams) continue;
          add('Mai thi rồi', '${o.event.title}$where, ${_hm(o.start)}', o.start.subtract(const Duration(days: 1)));
          addInsist('Thi sau $examLeadMin phút', '${o.event.title}$where', o.start.subtract(Duration(minutes: examLeadMin)));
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
          addInsist('Ca làm sau $shiftLeadMin phút', '${o.event.title}$where',
              o.start.subtract(Duration(minutes: shiftLeadMin)));
        case EventKind.meeting:
        case EventKind.event:
          if (!meetings || o.event.isPrivate) continue;
          add('${kind == EventKind.meeting ? 'Buổi hẹn' : 'Sự kiện'} sau $meetLeadMin phút', '${o.event.title}$where',
              o.start.subtract(Duration(minutes: meetLeadMin)));
        case EventKind.trip:
          if (!meetings) continue;
          add('Mai đi ${o.event.place ?? 'chơi'} rồi', '${o.event.title}, ${_hm(o.start)}$where',
              o.start.subtract(const Duration(days: 1)));
          add('Chuyến đi sau 2 giờ', '${o.event.title}$where', o.start.subtract(const Duration(hours: 2)));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Bản tin sáng (D3, mục 10R): mỗi ngày một thông báo chữ lúc [briefAt], gom sự kiện của ngày đó và thay đổi
  /// mới. Mặc định tắt vì nhắc là rủ chứ không làm phiền. Lên lịch [days] ngày tới; dữ liệu đổi thì tính lại.
  List<Reminder> briefs(List<Occurrence> occ, DateTime now, {int days = 7}) {
    final at = briefAt;
    if (at == null) return const [];
    final out = <Reminder>[];
    final today = DateTime(now.year, now.month, now.day);
    for (var i = 0; i < days; i++) {
      final day = today.add(Duration(days: i));
      final when = day.add(Duration(minutes: at));
      if (!when.isAfter(now)) continue;
      final list = occ
          .where((o) => o.start.year == day.year && o.start.month == day.month && o.start.day == day.day)
          .where((o) => !o.event.isPrivate)
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      if (list.isEmpty) continue;
      final counts = <String, int>{};
      for (final o in list) {
        final k = switch (o.event.kind) {
          EventKind.klass => 'buổi học',
          EventKind.shift => 'ca làm',
          EventKind.exam => 'lịch thi',
          EventKind.deadline => 'hạn nộp',
          EventKind.meeting => 'buổi hẹn',
          EventKind.trip => 'chuyến đi',
          EventKind.event => 'sự kiện',
        };
        counts[k] = (counts[k] ?? 0) + 1;
      }
      final summary = counts.entries.map((e) => '${e.value} ${e.key}').join(', ');
      final changed = list.where((o) => o.changed).toList();
      final first = list.first;
      final body = StringBuffer('Đầu tiên: ${first.event.title} ${_hm(first.start)}');
      if ((first.location ?? '').isNotEmpty) body.write(' · ${first.location}');
      if (changed.isNotEmpty) {
        body.write('. Vừa đổi: ${changed.map((o) => '${o.event.title} ${o.location ?? _hm(o.start)}').join(', ')}');
      }
      out.add(Reminder('Hôm nay có $summary', body.toString(), when));
    }
    return out;
  }

  /// Nhắc việc cần làm: mặc định 1 ngày và 3 giờ trước hạn (như hạn nộp), hoặc theo mốc người dùng đặt.
  /// Việc đã xong (kể cả từng lần của việc lặp) và việc chưa có hạn không nhắc.
  List<Reminder> planTasks(List<TaskOcc> tasks, DateTime now) {
    final out = <Reminder>[];
    for (final t in tasks) {
      if (t.done || !t.dated) continue;
      final m = t.task.reminderMin;
      void add(String title, DateTime at) {
        if (at.isAfter(now)) out.add(Reminder(title, '${t.task.title}, hạn ${_hm(t.due)}', at));
      }

      if (m == null) {
        if (!deadlines) continue;
        add('Mai đến hạn', t.due.subtract(const Duration(days: 1)));
        add('Còn 3 giờ tới hạn', t.due.subtract(const Duration(hours: 3)));
      } else if (m >= 0) {
        add(m == 0 ? 'Đến hạn' : 'Còn ${_lead(m)} tới hạn', t.due.subtract(Duration(minutes: m)));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  static String _lead(int m) => m >= 1440 && m % 1440 == 0
      ? '${m ~/ 1440} ngày'
      : (m >= 60 && m % 60 == 0 ? '${m ~/ 60} giờ' : '$m phút');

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
