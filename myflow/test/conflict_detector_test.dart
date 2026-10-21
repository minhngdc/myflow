import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/conflict_detector.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final day = DateTime(2026, 10, 5);
  DateTime at(int h, [int m = 0]) => DateTime(day.year, day.month, day.day, h, m);

  Occurrence occ(String id, int sh, int eh, {String? room, int sm = 0, int em = 0, EventKind kind = EventKind.klass}) {
    final e = CalEvent(id: id, kind: kind, title: id, location: room, start: at(sh, sm), end: at(eh, em));
    return Occurrence(e, e.start, e.end, room);
  }

  final detector = ConflictDetector();

  test('không trùng thì không báo', () {
    expect(detector.find([occ('a', 8, 9), occ('b', 9, 10), occ('c', 13, 14)]), isEmpty);
  });

  test('hai buổi chồng giờ thì báo overlap', () {
    final r = detector.find([occ('a', 8, 10), occ('b', 9, 11)]);
    expect(r.length, 1);
    expect(r.single.reason, 'overlap');
  });

  test('ca làm trùng giờ thi', () {
    final r = detector.find([occ('ca', 13, 17, kind: EventKind.shift), occ('thi', 15, 16, kind: EventKind.exam)]);
    expect(r.single.reason, 'overlap');
  });

  test('buổi nối tiếp sát nhau không bị coi là trùng', () {
    expect(detector.find([occ('a', 8, 9), occ('b', 9, 10)]), isEmpty);
  });

  test('hạn nộp là một mốc, không tính trùng giờ', () {
    final due = CalEvent(id: 'h', kind: EventKind.deadline, title: 'Nộp bài', start: at(9), end: at(9));
    expect(detector.find([occ('a', 8, 10), Occurrence(due, due.start, due.end, null)]), isEmpty);
  });

  test('thi đè lịch hẹn nha khoa thì báo', () {
    final r = detector.find([occ('kham', 7, 9, sm: 30, kind: EventKind.event), occ('thi', 8, 9, em: 30, kind: EventKind.exam)]);
    expect(r.single.reason, 'overlap');
  });
}
