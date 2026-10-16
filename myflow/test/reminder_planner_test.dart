import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/reminder_planner.dart';

void main() {
  final now = DateTime(2026, 10, 5, 8);
  Occurrence occ(EventKind k, DateTime start,
      {String? room, bool changed = false, String? oldRoom}) {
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
      occ(EventKind.klass,
          DateTime(2026, 10, 5, 8, 10)), // mốc nhắc 7:40 đã qua
    ], [], now);
    expect(r.length, 1);
    expect(r.single.at, DateTime(2026, 10, 5, 8, 30));
    expect(r.single.body, contains('B101'));
  });

  test('ca làm cũng được nhắc, lịch thi và sự kiện thì không', () {
    final start = DateTime(2026, 10, 6, 9);
    final r = ReminderPlanner().plan([
      occ(EventKind.shift, start),
      occ(EventKind.exam, start),
      occ(EventKind.event, start)
    ], [], now);
    expect(r.length, 1);
    expect(r.single.title, contains('Ca làm'));
  });

  test('hạn nộp: nhắc trước 1 ngày và 3 giờ', () {
    final due = DateTime(2026, 10, 6, 12);
    final r = ReminderPlanner()
        .plan([], [TaskItem(id: 't', title: 'Bài tập', due: due)], now);
    expect(r.map((x) => x.at),
        [DateTime(2026, 10, 5, 12), DateTime(2026, 10, 6, 9)]);
  });

  test(
      'hạn còn dưới 1 ngày chỉ có nhắc 3 giờ; việc xong hoặc quá hạn không nhắc',
      () {
    final p = ReminderPlanner();
    expect(
        p.plan(
            [],
            [TaskItem(id: 't', title: 'a', due: DateTime(2026, 10, 5, 20))],
            now).length,
        1);
    expect(
        p.plan([], [
          TaskItem(id: 't', title: 'a', due: DateTime(2026, 10, 7), done: true)
        ], now),
        isEmpty);
    expect(
        p.plan(
            [],
            [TaskItem(id: 't', title: 'a', due: DateTime(2026, 10, 5, 7))],
            now),
        isEmpty);
  });

  test('đổi phòng được nhận ra một lần', () {
    final o = occ(EventKind.klass, DateTime(2026, 10, 6, 9),
        room: 'B202', oldRoom: 'B101', changed: true);
    final key = ReminderPlanner.roomChangeKey(o);
    expect(key, isNotNull);
    final p = ReminderPlanner();
    expect(p.newRoomChanges([o], {}), [o]);
    expect(p.newRoomChanges([o], {key!}), isEmpty);
  });

  test('dời giờ giữ nguyên phòng thì không phải đổi phòng', () {
    final o = occ(EventKind.klass, DateTime(2026, 10, 6, 9),
        room: 'B101', changed: true);
    expect(ReminderPlanner.roomChangeKey(o), isNull);
  });
}
