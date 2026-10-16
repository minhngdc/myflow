import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/conflict_detector.dart';
import 'package:myflow/domain/models.dart';

void main() {
  final day = DateTime(2026, 10, 5);
  DateTime at(int h, [int m = 0]) =>
      DateTime(day.year, day.month, day.day, h, m);

  Occurrence occ(String id, int sh, int eh,
      {String? room,
      int sm = 0,
      int em = 0,
      EventKind kind = EventKind.klass}) {
    final e = CalEvent(
        id: id,
        kind: kind,
        title: id,
        location: room,
        start: at(sh, sm),
        end: at(eh, em));
    return Occurrence(e, e.start, e.end, room);
  }

  final detector = ConflictDetector(
    campusByPrefix: {'B': 'B', 'N': 'N', 'B1': 'B'},
    travelMin: {'B|N': 45},
  );

  test('không trùng thì không báo', () {
    expect(detector.find([occ('a', 8, 9), occ('b', 9, 10), occ('c', 13, 14)]),
        isEmpty);
  });

  test('hai buổi chồng giờ thì báo overlap', () {
    final r = detector.find([occ('a', 8, 10), occ('b', 9, 11)]);
    expect(r.length, 1);
    expect(r.single.reason, 'overlap');
  });

  test('ca làm trùng giờ thi', () {
    final r = detector.find([
      occ('ca', 13, 17, kind: EventKind.shift),
      occ('thi', 15, 16, kind: EventKind.exam)
    ]);
    expect(r.single.reason, 'overlap');
  });

  test('buổi nối tiếp sát nhau không bị coi là trùng', () {
    expect(detector.find([occ('a', 8, 9), occ('b', 9, 10)]), isEmpty);
  });

  test('hai cơ sở, nghỉ ngắn hơn thời gian di chuyển thì báo travel', () {
    final r = detector.find([
      occ('a', 8, 9, room: 'B101'),
      occ('b', 9, 10, sm: 30, em: 30, room: 'N201')
    ]);
    expect(r.length, 1);
    expect(r.single.reason, 'travel');
    expect(r.single.needMin, 45);
  });

  test('hai cơ sở, nghỉ đủ dài thì không báo', () {
    final r = detector.find([
      occ('a', 8, 9, room: 'B101'),
      occ('b', 10, 11, sm: 30, em: 30, room: 'N201')
    ]);
    expect(r, isEmpty);
  });

  test('cùng cơ sở thì không cần di chuyển', () {
    expect(
        detector.find([
          occ('a', 8, 9, room: 'B101'),
          occ('b', 9, 10, sm: 5, em: 5, room: 'B205')
        ]),
        isEmpty);
  });

  test('thiếu phút di chuyển hoặc phòng thì không báo', () {
    expect(
        detector.find(
            [occ('a', 8, 9, room: 'B101'), occ('b', 9, 10, sm: 5, em: 5)]),
        isEmpty);
    expect(
        ConflictDetector(campusByPrefix: {'B': 'B', 'N': 'N'}).find([
          occ('a', 8, 9, room: 'B1'),
          occ('b', 9, 10, sm: 5, em: 5, room: 'N1')
        ]),
        isEmpty);
  });

  test('tra cơ sở theo tiền tố dài nhất, không phân biệt hoa thường', () {
    expect(detector.campusOf('b101'), 'B');
    expect(detector.campusOf('X9'), isNull);
    expect(detector.campusOf(null), isNull);
  });

  test('travelMin tra được cả hai chiều', () {
    final r = detector.find([
      occ('a', 8, 9, room: 'N1'),
      occ('b', 9, 10, sm: 20, em: 20, room: 'B1')
    ]);
    expect(r.single.reason, 'travel');
  });
}
