import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

void main() {
  // Mốc: thứ 2, 05/10/2026, 10:00
  final anchor = DateTime(2026, 10, 5, 10, 0);
  final p = VnDateTimeParser();

  test('ngày tuyệt đối kèm giờ', () {
    final r = p.parse('Hạn nộp 23h59 ngày 12/10', anchor);
    expect(r.start, DateTime(2026, 10, 12, 23, 59));
    expect(r.hasDate && r.hasTime, isTrue);
  });

  test('thứ trong tuần này kèm giờ chiều', () {
    final r = p.parse('Thứ 6 này 14h30 họp nhóm', anchor);
    expect(r.start, DateTime(2026, 10, 9, 14, 30));
  });

  test('thứ 2 tuần sau theo tiết (bảng tiết mặc định)', () {
    final r = p.parse('Thứ 2 tuần sau tiết 1-3', anchor);
    expect(r.start, DateTime(2026, 10, 12, 7, 0));
    expect(r.end, DateTime(2026, 10, 12, 9, 30));
  });

  test('"mai" tính theo lúc chụp, không theo lúc xử lý', () {
    final r = p.parse('mai 7g nộp quiz', anchor);
    expect(r.start, DateTime(2026, 10, 6, 7, 0));
  });

  test('ngày đã qua hơn nửa năm thì sang năm sau', () {
    final r = p.parse('nộp trước 5/1', anchor);
    expect(r.start, DateTime(2027, 1, 5));
    expect(r.hasTime, isFalse);
  });

  test('thứ bảy không bị nhầm thành thứ ba', () {
    final r = p.parse('thứ bảy học bù', anchor);
    expect(r.start!.weekday, DateTime.saturday);
  });

  test('mã phòng không bị đọc thành ngày', () {
    final r = p.parse('Phòng B1-305', anchor);
    expect(r.found, isFalse);
  });

  test('viết tắt T6 và CN', () {
    expect(p.parse('T6 14h họp', anchor).start, DateTime(2026, 10, 9, 14));
    expect(p.parse('CN 9h học bù', anchor).start, DateTime(2026, 10, 11, 9));
  });

  test('buổi trong ngày và hạn trước giờ', () {
    expect(p.parse('tối nay', anchor).start, DateTime(2026, 10, 5, 19));
    expect(p.parse('sáng thứ 3', anchor).start, DateTime(2026, 10, 6, 8));
    expect(p.parse('trước 17h ngày 15/10', anchor).start, DateTime(2026, 10, 15, 17));
  });
}
