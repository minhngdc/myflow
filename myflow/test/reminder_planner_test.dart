import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/reminder_planner.dart';

void main() {
  final now = DateTime(2026, 10, 5, 8);
  Occurrence occ(EventKind k, DateTime start, {String? room, bool changed = false, String? oldRoom}) {
    final e = CalEvent(
        id: 'e',
        kind: k,
        title: 'Toán',
        location: oldRoom ?? room,
        start: start,
        end: start.add(const Duration(hours: 2)));
    return Occurrence(e, start, e.end, room, changed: changed);
  }

  test('nhắc 30 phút trước buổi học, bỏ mốc đã qua', () {
    final r = ReminderPlanner().plan([
      occ(EventKind.klass, DateTime(2026, 10, 5, 9), room: 'B101'),
      occ(EventKind.klass, DateTime(2026, 10, 5, 8, 10)), // mốc nhắc 7:40 đã qua
    ], now);
    expect(r.length, 1);
    expect(r.single.at, DateTime(2026, 10, 5, 8, 30));
    expect(r.single.body, contains('B101'));
  });

  test('ca làm và buổi hẹn được nhắc; lịch thi chỉ nhắc khi bật', () {
    final start = DateTime(2026, 10, 6, 9);
    final r = ReminderPlanner()
        .plan([occ(EventKind.shift, start), occ(EventKind.exam, start), occ(EventKind.meeting, start)], now);
    expect(r.length, 2);
    expect(r.map((x) => x.title), containsAll([contains('Ca làm'), contains('Buổi hẹn')]));
  });

  Occurrence due(DateTime at) {
    final e = CalEvent(id: 'h', kind: EventKind.deadline, title: 'Bài tập', start: at, end: at);
    return Occurrence(e, at, at, null);
  }

  test('hạn nộp: nhắc trước 1 ngày và 3 giờ', () {
    final r = ReminderPlanner().plan([due(DateTime(2026, 10, 6, 12))], now);
    expect(r.map((x) => x.at), [DateTime(2026, 10, 5, 12), DateTime(2026, 10, 6, 9)]);
  });

  test('hạn còn dưới 1 ngày chỉ có nhắc 3 giờ; hạn đã qua không nhắc; tắt trong Cài đặt thì thôi', () {
    final p = ReminderPlanner();
    expect(p.plan([due(DateTime(2026, 10, 5, 20))], now).length, 1);
    expect(p.plan([due(DateTime(2026, 10, 5, 7))], now), isEmpty);
    expect(ReminderPlanner.fromSettings(const {'rem_deadline': '0'}).plan([due(DateTime(2026, 10, 7))], now), isEmpty);
  });

  test('đổi phòng được nhận ra một lần', () {
    final o = occ(EventKind.klass, DateTime(2026, 10, 6, 9), room: 'B202', oldRoom: 'B101', changed: true);
    final key = ReminderPlanner.roomChangeKey(o);
    expect(key, isNotNull);
    final p = ReminderPlanner();
    expect(p.newRoomChanges([o], {}), [o]);
    expect(p.newRoomChanges([o], {key!}), isEmpty);
  });

  test('dời giờ giữ nguyên phòng thì không phải đổi phòng', () {
    final o = occ(EventKind.klass, DateTime(2026, 10, 6, 9), room: 'B101', changed: true);
    expect(ReminderPlanner.roomChangeKey(o), isNull);
  });

  test('nhắc kiên trì chỉ cho giờ thi và ca làm, tắt được', () {
    final list = [
      occ(EventKind.exam, DateTime(2026, 10, 7, 8)),
      occ(EventKind.shift, DateTime(2026, 10, 6, 13)),
      occ(EventKind.klass, DateTime(2026, 10, 6, 9)),
    ];
    final on = ReminderPlanner.fromSettings(const {}).plan(list, now);
    expect(on.where((r) => r.insistent).map((r) => r.title), containsAll(['Thi sau 60 phút', 'Ca làm sau 45 phút']));
    expect(on.where((r) => r.title.startsWith('Buổi học')).single.insistent, isFalse);
    expect(on.where((r) => r.title == 'Mai thi rồi').single.insistent, isFalse);
    final off = ReminderPlanner.fromSettings(const {'rem_insist': '0'}).plan(list, now);
    expect(off.any((r) => r.insistent), isFalse);
  });

  test('bản tin sáng mặc định tắt; bật thì mỗi ngày có lịch một thông báo lúc 7:00', () {
    final list = [
      occ(EventKind.klass, DateTime(2026, 10, 6, 9), room: 'B101'),
      occ(EventKind.exam, DateTime(2026, 10, 6, 13)),
      occ(EventKind.klass, DateTime(2026, 10, 8, 7), room: 'B2-402', changed: true, oldRoom: 'B1-305'),
    ];
    expect(ReminderPlanner.fromSettings(const {}).briefs(list, now), isEmpty);
    final b = ReminderPlanner.fromSettings(const {'brief': '1'}).briefs(list, now);
    expect(b.map((r) => r.at), [DateTime(2026, 10, 6, 7), DateTime(2026, 10, 8, 7)]);
    expect(b.first.title, 'Hôm nay có 1 buổi học, 1 lịch thi');
    expect(b.last.body, contains('Vừa đổi: Toán B2-402'));
    final late = ReminderPlanner.fromSettings(const {'brief': '1', 'brief_at': '1260'}).briefs(list, now);
    expect(late.first.at, DateTime(2026, 10, 6, 21));
  });
}
