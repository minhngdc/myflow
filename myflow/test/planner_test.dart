import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/planner.dart';

void main() {
  final day = DateTime(2026, 10, 5);
  DateTime at(int h, [int m = 0]) => DateTime(day.year, day.month, day.day, h, m);

  test('khoảng trống trừ giờ bận', () {
    final slots = Planner().freeSlots([TimeRange(at(9), at(10))], at(8), at(12));
    expect(slots.length, 2);
    expect(slots[0].start, at(8));
    expect(slots[0].end, at(9));
    expect(slots[1].start, at(10));
    expect(slots[1].end, at(12));
  });

  test('việc gấp và vừa khít được gợi ý trước', () {
    final tasks = [
      TaskItem(id: 'a', title: 'Quiz', due: at(23), estimateMin: 30),
      TaskItem(id: 'b', title: 'Đọc sách', due: DateTime(2026, 10, 20), estimateMin: 30),
    ];
    final r = Planner().nowWhat(tasks, TimeRange(at(10), at(10, 40)), at(10));
    expect(r.first.task.id, 'a');
  });

  test('EDF báo quá tải khi không đủ giờ trống trước hạn', () {
    final tasks = [TaskItem(id: 'a', title: 'Tiểu luận', due: at(12), estimateMin: 240)];
    final checks = Planner().edf(tasks, [TimeRange(at(9), at(10))], at(8));
    expect(checks.single.overloaded, isTrue);
    expect(checks.single.availableMin, 180);
    expect(checks.single.deficitMin, 60);
  });

  test('hệ số ước lượng học từ thời gian làm thật', () {
    final k = Planner.updateK(1.0, 90, 60);
    expect(k, closeTo(1.15, 1e-9));
  });
}
