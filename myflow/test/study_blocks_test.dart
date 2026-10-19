import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/planner.dart';

void main() {
  final now = DateTime(2026, 3, 2, 8); // thứ Hai
  final planner = Planner();

  test('EDF: hạn sớm xếp trước, khối 25 phút nằm trước hạn và không chồng nhau', () {
    final a = TaskItem(id: 'a', title: 'A', due: DateTime(2026, 3, 3, 12), estimateMin: 50);
    final b = TaskItem(id: 'b', title: 'B', due: DateTime(2026, 3, 6, 12), estimateMin: 75);
    final plan = planner.scheduleBlocks([b, a], const [], now);
    expect(plan.unplaced, isEmpty);
    expect(plan.blocks.where((x) => x.task.id == 'a').length, 2);
    expect(plan.blocks.where((x) => x.task.id == 'b').length, 3);
    for (final x in plan.blocks) {
      expect(x.range.duration.inMinutes, 25);
      expect(x.range.end.isAfter(x.task.due!), isFalse);
    }
    final sorted = [...plan.blocks]..sort((p, q) => p.range.start.compareTo(q.range.start));
    for (var i = 1; i < sorted.length; i++) {
      expect(sorted[i].range.start.isBefore(sorted[i - 1].range.end), isFalse);
    }
  });

  test('khối không đè lên giờ bận', () {
    final busy = [TimeRange(DateTime(2026, 3, 2, 8), DateTime(2026, 3, 2, 20))];
    final t = TaskItem(id: 'a', title: 'A', due: DateTime(2026, 3, 2, 23), estimateMin: 25);
    final plan = planner.scheduleBlocks([t], busy, now);
    expect(plan.blocks.single.range.start.hour, greaterThanOrEqualTo(20));
  });

  test('không đủ giờ trống thì báo số khối thiếu', () {
    final t = TaskItem(id: 'a', title: 'A', due: DateTime(2026, 3, 2, 9), estimateMin: 200);
    final plan = planner.scheduleBlocks([t], const [], now);
    expect(plan.blocks.length, 2);
    expect(plan.unplaced[t], 6);
  });

  test('việc đã quá hạn hoặc đã xong bị bỏ qua', () {
    final late = TaskItem(id: 'l', title: 'L', due: DateTime(2026, 3, 1), estimateMin: 60);
    final done = TaskItem(id: 'd', title: 'D', due: DateTime(2026, 3, 5), done: true);
    expect(planner.scheduleBlocks([late, done], const [], now).blocks, isEmpty);
  });

  test('ôn thi tính lùi: ngày sát kỳ thi trước, không xếp vào ngày thi, tối đa 2 khối/ngày', () {
    final exam = TaskItem(id: 'e', title: 'Thi', due: DateTime(2026, 3, 6, 9));
    final plan = planner.examBlocks(exam, DateTime(2026, 3, 6, 9), const [], now, totalBlocks: 6);
    expect(plan.blocks.length, 6);
    expect(plan.unplaced, isEmpty);
    expect(plan.blocks.any((b) => b.range.start.day == 6), isFalse);
    final perDay = <int, int>{};
    for (final b in plan.blocks) {
      perDay[b.range.start.day] = (perDay[b.range.start.day] ?? 0) + 1;
    }
    expect(perDay.values.every((n) => n <= 2), isTrue);
    expect(perDay.keys.toSet(), {3, 4, 5});
  });

  test('ôn thi: ít ngày thì tăng số khối mỗi ngày thay vì bỏ khối', () {
    final exam = TaskItem(id: 'e', title: 'Thi', due: DateTime(2026, 3, 3, 9));
    final plan = planner.examBlocks(exam, DateTime(2026, 3, 3, 9), const [], now, totalBlocks: 5);
    expect(plan.blocks.length, 5);
    expect(plan.blocks.every((b) => b.range.start.day == 2), isTrue);
  });
}
