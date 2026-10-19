import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/core/time_utils.dart';
import 'package:myflow/domain/ask_protocol.dart';
import 'package:myflow/domain/conflict_detector.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/planner.dart';
import 'package:myflow/domain/reminder_planner.dart';

void main() {
  final day = DateTime(2026, 10, 15);
  DateTime at(int d, int h, [int m = 0]) => DateTime(day.year, day.month, day.day + d, h, m);

  group('Xếp khối EDF', () {
    test('việc hạn sớm được xếp trước, khối không vượt hạn, phần thiếu được báo', () {
      final a = TaskItem(id: 'a', title: 'Slide', due: at(0, 12), estimateMin: 60);
      final b = TaskItem(id: 'b', title: 'Ôn thi', due: at(0, 14), estimateMin: 240);
      final plan = Planner().scheduleBlocks([b, a], [TimeRange(at(0, 11), at(0, 12, 30))], at(0, 10));
      expect(plan.blocks.first.task.id, 'a');
      expect(plan.blocks.first.start, at(0, 10));
      expect(plan.blocks.first.end, at(0, 11));
      // b chỉ còn 12:30–14:00 = 90 phút trước hạn → thiếu 150 phút
      expect(plan.blocks.where((x) => x.task.id == 'b').fold<int>(0, (s, x) => s + x.minutes), 90);
      expect(plan.unplaced[b], 150);
    });

    test('nhân hệ số k khi xếp', () {
      final a = TaskItem(id: 'a', title: 'Bài', due: at(1, 22), estimateMin: 50);
      final plan = Planner().scheduleBlocks([a], const [], at(0, 10), k: 1.2);
      expect(plan.blocks.single.minutes, 60);
      expect(plan.unplaced, isEmpty);
    });
  });

  test('kế hoạch tính lùi: mốc cuối trước ngày thi, tổng phút giữ nguyên', () {
    final exam = DateTime(2027, 1, 5, 8);
    final ms = Planner.backward(exam, 1728, DateTime(2026, 10, 15, 10));
    expect(ms.length, 6);
    expect(ms.last.due, DateTime(2027, 1, 4, 21));
    expect(ms.fold<int>(0, (s, m) => s + m.minutes), 1728);
    for (var i = 1; i < ms.length; i++) {
      expect(ms[i].due.isAfter(ms[i - 1].due), isTrue);
    }
    expect(ms.last.minutes, lessThan(ms.first.minutes));
  });

  test('U có ba thành phần cộng lại bằng điểm', () {
    final t = TaskItem(id: 'a', title: 'Quiz', due: at(0, 20), estimateMin: 30, priority: 3);
    final r = Planner().nowWhat([t], TimeRange(at(0, 10), at(0, 11)), at(0, 10)).single;
    expect(r.priority + r.urgency + r.fit, closeTo(r.score, 1e-9));
    expect(r.priority, closeTo(0.3, 1e-9));
  });

  group('Nhắc theo loại', () {
    Occurrence occ(EventKind k, DateTime s) {
      final e = CalEvent(id: k.name, kind: k, title: k.name, start: s, end: s.add(const Duration(hours: 2)));
      return Occurrence(e, s, e.end, null);
    }

    test('lịch thi: 1 ngày và 60 phút trước; ca làm 45 phút', () {
      final r = ReminderPlanner.fromSettings(const {})
          .plan([occ(EventKind.exam, at(2, 8)), occ(EventKind.shift, at(1, 7))], const [], at(0, 10));
      expect(r.map((x) => x.at), [at(1, 6, 15), at(1, 8), at(2, 7)]);
    });

    test('tắt nhắc buổi học trong Cài đặt thì không nhắc', () {
      final r = ReminderPlanner.fromSettings(const {'rem_class': '0'})
          .plan([occ(EventKind.klass, at(1, 7))], const [], at(0, 10));
      expect(r, isEmpty);
    });
  });

  test('C8: buổi hẹn đã chốt bị ca mới đè thì báo', () {
    final meet = CalEvent(
        id: 'm', kind: EventKind.meeting, title: 'Họp slide', start: at(5, 15, 20), end: at(5, 17), teamId: 't');
    final shift = CalEvent(id: 's', kind: EventKind.shift, title: 'Ca chiều', start: at(5, 14), end: at(5, 18));
    final other = CalEvent(id: 'o', kind: EventKind.klass, title: 'Học', start: at(5, 8), end: at(5, 10));
    final occ = [meet, shift, other].map((e) => Occurrence(e, e.start, e.end, null)).toList();
    final c = ConflictDetector.meetingClashes(occ);
    expect(c.single.a.event.id, 'm');
    expect(c.single.b.event.id, 's');
  });

  test('mã xin dời và tách nhiều mã trả lời trong một đoạn chữ', () {
    final code =
        AskProtocol.encodeReschedule(RescheduleRequest(title: 'Họp slide', start: at(5, 15, 20), name: 'Minh'));
    final back = AskProtocol.decodeReschedule('Minh nhờ dời: $code cảm ơn')!;
    expect(back.title, 'Họp slide');
    expect(back.start, at(5, 15, 20));
    final r1 = AskProtocol.encodeReply(const AskReply(askId: 'a', name: 'Lan', slotYes: [true, false]));
    final r2 = AskProtocol.encodeReply(const AskReply(askId: 'a', name: 'Huy', slotYes: [false, true]));
    final found = AskProtocol.extractCodes('Lan: $r1\nHuy gửi $r2. $r1', AskProtocol.replyPrefix);
    expect(found, [r1, r2]);
  });

  test('spanText đổi sang ngày khi từ 24 giờ trở lên', () {
    expect(spanText(90), '1 giờ 30 phút');
    expect(spanText(29 * 60), '1 ngày 5 giờ');
    expect(spanText(257 * 60 + 18), '10 ngày');
  });
}
