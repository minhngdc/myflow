import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/core/time_utils.dart';
import 'package:myflow/domain/ask_protocol.dart';
import 'package:myflow/domain/conflict_detector.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/reminder_planner.dart';

void main() {
  final day = DateTime(2026, 10, 15);
  DateTime at(int d, int h, [int m = 0]) => DateTime(day.year, day.month, day.day + d, h, m);

  group('Nhắc theo loại', () {
    Occurrence occ(EventKind k, DateTime s) {
      final e = CalEvent(id: k.name, kind: k, title: k.name, start: s, end: s.add(const Duration(hours: 2)));
      return Occurrence(e, s, e.end, null);
    }

    test('lịch thi: 1 ngày và 60 phút trước; ca làm 45 phút', () {
      final r = ReminderPlanner.fromSettings(const {})
          .plan([occ(EventKind.exam, at(2, 8)), occ(EventKind.shift, at(1, 7))], at(0, 10));
      expect(r.map((x) => x.at), [at(1, 6, 15), at(1, 8), at(2, 7)]);
    });

    test('tắt nhắc buổi học trong Cài đặt thì không nhắc', () {
      final r = ReminderPlanner.fromSettings(const {'rem_class': '0'})
          .plan([occ(EventKind.klass, at(1, 7))], at(0, 10));
      expect(r, isEmpty);
    });
  });

  test('H6: buổi hẹn đã chốt bị ca mới đè thì báo', () {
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
