import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/data/app_data.dart';
import 'package:myflow/domain/conflict_detector.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/occurrence.dart';
import 'package:myflow/domain/reminder_planner.dart';
import 'package:myflow/domain/tasks.dart';

// Kiểm thử lõi V14: lặp và ngoại lệ (REC-*), việc cần làm (TASK-*), đếm ngược (CD-*), khoảng đệm (F08).
void main() {
  CalEvent ev(String id, DateTime s,
          {Duration len = const Duration(hours: 1),
          Repeat repeat = Repeat.none,
          bool pinned = false,
          DateTime? until}) =>
      CalEvent(
          id: id,
          kind: EventKind.event,
          title: id,
          start: s,
          end: s.add(len),
          repeat: repeat,
          pinned: pinned,
          until: until);

  AppData data(
          {List<CalEvent> events = const [], List<TaskItem> tasks = const [], List<EventException> xs = const []}) =>
      AppData(events: events, exceptions: xs, pending: const [], teams: const [], settings: const {}, tasks: tasks);

  group('Lặp (REC)', () {
    test('hằng ngày, hằng tháng bỏ tháng không có ngày 31, hằng năm 29/02 chỉ năm nhuận', () {
      final daily = expandOccurrences([ev('d', DateTime(2026, 10, 1, 7), repeat: Repeat.daily)], const [],
          DateTime(2026, 10, 5), DateTime(2026, 10, 8));
      expect(daily.map((o) => o.start.day), [5, 6, 7]);
      final monthly = expandOccurrences([ev('m', DateTime(2026, 1, 31, 9), repeat: Repeat.monthly)], const [],
          DateTime(2026, 1, 1), DateTime(2026, 6, 1));
      expect(monthly.map((o) => o.start.month), [1, 3, 5]);
      final leap = expandOccurrences([ev('y', DateTime(2024, 2, 29, 9), repeat: Repeat.yearly)], const [],
          DateTime(2024, 1, 1), DateTime(2029, 1, 1));
      expect(leap.map((o) => o.start.year), [2024, 2028]);
    });

    test('REC-01: bỏ một lần chỉ mất đúng lần đó, chuỗi còn sống', () {
      final e = ev('w', DateTime(2026, 10, 5, 9), repeat: Repeat.weekly);
      final xs = [EventException(id: 'x', eventId: 'w', originalDate: DateTime(2026, 10, 12), action: 'cancel')];
      final occ = expandOccurrences([e], xs, DateTime(2026, 10, 1), DateTime(2026, 10, 27));
      expect(occ.map((o) => o.start.day), [5, 19, 26]);
    });

    test('REC-02: kết thúc chuỗi trước một ngày giữ các lần trước', () {
      final e = ev('w', DateTime(2026, 10, 5, 9), repeat: Repeat.weekly, until: DateTime(2026, 10, 18, 23, 59));
      final occ = expandOccurrences([e], const [], DateTime(2026, 10, 1), DateTime(2026, 11, 30));
      expect(occ.map((o) => o.start.day), [5, 12]);
    });

    test('sự kiện qua đêm bắt đầu hôm trước vẫn hiện ở hôm sau', () {
      final e = ev('n', DateTime(2026, 10, 5, 22), len: const Duration(hours: 4), repeat: Repeat.daily);
      final occ = expandOccurrences([e], const [], DateTime(2026, 10, 6), DateTime(2026, 10, 6, 3));
      expect(occ.single.start, DateTime(2026, 10, 5, 22));
    });
  });

  group('Việc cần làm (TASK)', () {
    final now = DateTime(2026, 10, 26, 9);

    test('TASK-02: việc lặp xong một kỳ, kỳ sau vẫn còn và chưa xong', () {
      final t = TaskItem(
          id: 't',
          title: 'Tiền điện',
          due: DateTime(2026, 10, 20, 20),
          repeat: Repeat.weekly,
          doneKeys: {'20261020'},
          createdAt: now);
      final occ = expandTasks([t], DateTime(2026, 10, 19), DateTime(2026, 11, 3));
      expect(occ.map((o) => (o.due.day, o.done)), [(20, true), (27, false)]);
    });

    test('quá hạn chưa xong được giữ lại và lên đầu danh sách việc', () {
      final late = TaskItem(id: 'a', title: 'Trễ', due: DateTime(2026, 10, 24, 17), createdAt: now);
      final soon = TaskItem(id: 'b', title: 'Sắp', due: DateTime(2026, 10, 27, 17), createdAt: now);
      final done = TaskItem(id: 'c', title: 'Xong', due: DateTime(2026, 10, 23, 17), done: true, createdAt: now);
      final open = data(tasks: [soon, late, done]).openTasks(now);
      expect(open.map((o) => o.task.id), ['a', 'b']);
      expect(open.first.overdue(now), isTrue);
    });

    test('A05: việc chưa có hạn vẫn nằm trong danh sách Việc, cuối cùng, không quá hạn, không lên Lịch', () {
      final free = TaskItem(id: 'f', title: 'Mua quà', createdAt: now);
      final soon = TaskItem(id: 'b', title: 'Sắp', due: DateTime(2026, 10, 27, 17), createdAt: now);
      final d = data(tasks: [free, soon]);
      final open = d.openTasks(now);
      expect(open.map((o) => o.task.id), ['b', 'f']);
      expect(open.last.dated, isFalse);
      expect(open.last.overdue(DateTime(2099)), isFalse);
      // Lịch chỉ lấy việc có hạn; việc chưa hạn không chiếm giờ bận hay mốc nào.
      expect(d.taskOccurrences(DateTime(2026, 10, 1), DateTime(2026, 12, 1)).map((o) => o.task.id), ['b']);
      expect(ReminderPlanner().planTasks(d.openTasks(now), now).where((r) => r.title.contains('Mua quà')), isEmpty);
    });

    test('A05: việc chưa có hạn lưu và đọc lại được, đánh dấu xong được', () {
      final t = TaskItem(id: 'f', title: 'Mua quà', createdAt: now);
      final back = TaskItem.fromMap(t.toMap());
      expect(back.due, isNull);
      expect(back.copyWith(done: true).done, isTrue);
      expect(TaskItem.fromMap(back.copyWith(due: DateTime(2026, 11, 1, 9)).toMap()).due, DateTime(2026, 11, 1, 9));
      expect(back.copyWith(due: DateTime(2026, 11, 1), clearDue: true).due, isNull);
    });

    test('nhắc việc: mặc định 1 ngày và 3 giờ trước hạn; đã xong thì không nhắc', () {
      final t = TaskItem(id: 'a', title: 'Báo cáo', due: DateTime(2026, 10, 28, 17), createdAt: now);
      final r = ReminderPlanner().planTasks(expandTasks([t], now, DateTime(2026, 11, 5)), now);
      expect(r.map((x) => x.at), [DateTime(2026, 10, 27, 17), DateTime(2026, 10, 28, 14)]);
      final d = TaskItem(id: 'b', title: 'Xong', due: DateTime(2026, 10, 28, 17), done: true, createdAt: now);
      expect(ReminderPlanner().planTasks(expandTasks([d], now, DateTime(2026, 11, 5)), now), isEmpty);
    });
  });

  group('Đếm ngược (CD)', () {
    final now = DateTime(2026, 10, 26, 21);

    test('CD-01: chuyến đi sau 5 ngày → "Còn 5 ngày", tính theo ngày lịch', () {
      final c = data(events: [ev('trip', DateTime(2026, 10, 31, 6), pinned: true)]).countdowns(now).single;
      expect(c.daysLeft(now), 5);
      expect(c.label(now), 'Còn 5 ngày');
    });

    test('CD-02: không bật cờ thì không có, kể cả lịch thi gần', () {
      final exam = CalEvent(
          id: 'x',
          kind: EventKind.exam,
          title: 'Thi',
          start: DateTime(2026, 10, 28, 7),
          end: DateTime(2026, 10, 28, 9));
      expect(data(events: [exam]).countdowns(now), isEmpty);
    });

    test('CD-03 (A16): đã qua thì "Đã qua", không số âm; trong ngày là "Hôm nay"', () {
      final d = data(events: [
        ev('past', DateTime(2026, 10, 20, 9), pinned: true),
        ev('today', DateTime(2026, 10, 26, 23), pinned: true),
      ]);
      final list = d.countdowns(now);
      expect(list.map((c) => c.label(now)), ['Hôm nay', 'Đã qua']);
      expect(list.last.daysLeft(now), 0);
    });
  });

  test('F08: khoảng đệm 30 phút, hai buổi cách 10 phút → cảnh báo; 0 là tắt', () {
    final occ = expandOccurrences([
      ev('a', DateTime(2026, 10, 26, 9)),
      ev('b', DateTime(2026, 10, 26, 10, 10)),
      ev('c', DateTime(2026, 10, 26, 14)),
    ], const [], DateTime(2026, 10, 26), DateTime(2026, 10, 27));
    final g = ConflictDetector.gaps(occ, 30);
    expect(g.single.minutes, 10);
    expect(g.single.b.event.id, 'b');
    expect(ConflictDetector.gaps(occ, 0), isEmpty);
  });
}
