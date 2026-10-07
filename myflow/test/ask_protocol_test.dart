import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/ask_protocol.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final s1 = TimeRange(DateTime(2026, 10, 8, 15), DateTime(2026, 10, 8, 16));
  final s2 = TimeRange(DateTime(2026, 10, 9, 19), DateTime(2026, 10, 9, 20));
  final invite = AskInvite(
    id: 'ask1',
    title: 'Họp nhóm Marketing',
    slots: [s1, s2],
    options: ['Cà phê', 'Online'],
    expires: DateTime(2026, 10, 10),
  );

  test('mã mời đọc lại đúng, kể cả khi nằm trong tin nhắn Zalo', () {
    final code = AskProtocol.encodeInvite(invite);
    final back = AskProtocol.decodeInvite('Họp nhóm nè, dán vào MyFlow: $code cảm ơn')!;
    expect(back.id, 'ask1');
    expect(back.title, 'Họp nhóm Marketing');
    expect(back.slots.length, 2);
    expect(back.slots[1].start, s2.start);
    expect(back.options, ['Cà phê', 'Online']);
  });

  test('máy tự trả lời từ giờ bận, chỉ gửi bit', () {
    final yes = AskProtocol.autoAnswer(invite, [TimeRange(DateTime(2026, 10, 8, 14), DateTime(2026, 10, 8, 15, 30))]);
    expect(yes, [false, true]);
    final code = AskProtocol.encodeReply(AskReply(askId: 'ask1', name: 'An', slotYes: yes, optionYes: [true, false]));
    final r = AskProtocol.decodeReply(code)!;
    expect(r.slotYes, [false, true]);
    expect(r.optionYes, [true, false]);
  });

  test('đếm và chọn khung đông nhất, hoà thì chọn khung sớm hơn', () {
    final replies = [
      AskReply(askId: 'ask1', name: 'An', slotYes: [true, true]),
      AskReply(askId: 'ask1', name: 'Bình', slotYes: [true, false]),
      AskReply(askId: 'ask1', name: 'Chi', slotYes: [false, true]),
    ];
    final t = AskProtocol.tally(invite, replies);
    expect(t.slotCounts, [2, 2]);
    expect(t.best, 0);
    expect(t.slotNames[0], ['An', 'Bình']);
  });
}
