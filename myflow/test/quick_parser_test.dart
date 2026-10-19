import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/quick_parser.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

void main() {
  // Thứ Năm 15/10/2026, 10:20 (giờ giả lập của prototype).
  final anchor = DateTime(2026, 10, 15, 10, 20);
  final q = QuickParser(VnDateTimeParser());

  test('việc có hạn: "thứ 6 này 14h nộp báo cáo Marketing"', () {
    final r = q.parse('thứ 6 này 14h nộp báo cáo Marketing', anchor);
    expect(r.kind, QuickKind.task);
    expect(r.start, DateTime(2026, 10, 16, 14));
    expect(r.title, 'Nộp báo cáo Marketing');
    expect(r.confidence, greaterThan(0.8));
  });

  test('buổi hẹn có địa điểm: "mai 7h tối họp nhóm ở thư viện"', () {
    final r = q.parse('mai 7h tối họp nhóm ở thư viện', anchor);
    expect(r.kind, QuickKind.meeting);
    expect(r.start, DateTime(2026, 10, 16, 19));
    expect(r.end, DateTime(2026, 10, 16, 20));
    expect(r.title, 'Họp nhóm');
    expect(r.location, 'thư viện');
  });

  test('lịch thi theo ngày tuyệt đối', () {
    final r = q.parse('20/10 thi Tiếng Anh 9h30', anchor);
    expect(r.kind, QuickKind.exam);
    expect(r.start, DateTime(2026, 10, 20, 9, 30));
    expect(r.title, 'Thi Tiếng Anh');
  });

  test('không có giờ: việc hạn cuối ngày; không có ngày giờ thì độ tin cậy thấp', () {
    expect(q.parse('nộp tiểu luận CN', anchor).start, DateTime(2026, 10, 18, 23, 59));
    final r = q.parse('mua sách', anchor);
    expect(r.start, isNull);
    expect(r.confidence, lessThan(0.5));
  });
}
