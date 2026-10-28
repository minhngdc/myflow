import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/quick_parser.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

void main() {
  // Thứ Năm 15/10/2026, 10:20 (giờ giả lập của prototype).
  final anchor = DateTime(2026, 10, 15, 10, 20);
  final q = QuickParser(VnDateTimeParser());

  test('hạn nộp: "thứ 6 này 14h nộp báo cáo Marketing"', () {
    final r = q.parse('thứ 6 này 14h nộp báo cáo Marketing', anchor);
    expect(r.kind, QuickKind.deadline);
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

  group('tô ngày, giờ, nơi ngay khi gõ (V3)', () {
    String part(String t, TextSpanHit s) => t.substring(s.start, s.end);

    test('"mai 7h tối họp nhóm ở thư viện": ba phần được tô đúng chỗ', () {
      const t = 'mai 7h tối họp nhóm ở thư viện';
      final r = q.parse(t, anchor);
      final byKind = {for (final s in r.spans) s.kind: part(t, s)};
      expect(byKind[SpanKind.date], 'mai');
      expect(byKind[SpanKind.time], '7h tối');
      expect(byKind[SpanKind.place], 'thư viện');
      expect(r.start, DateTime(2026, 10, 16, 19));
      expect(r.location, 'thư viện');
      expect(r.title, 'Họp nhóm');
    });

    test('chạm bỏ phần đọc nhầm: "Mai" là tên bạn, không phải ngày mai', () {
      const t = 'cafe với Mai thứ 7 lúc 9h';
      final first = q.parse(t, anchor);
      expect(first.start, DateTime(2026, 10, 17, 9));
      const t2 = 'gặp mai 9h';
      final r = q.parse(t2, anchor);
      final mai = r.spans.firstWhere((s) => s.kind == SpanKind.date);
      final fixed = q.parse(t2, anchor, ignored: [mai]);
      expect(fixed.hasDate, isFalse);
      expect(fixed.title, 'Gặp mai');
      expect(fixed.spans.where((s) => s.kind == SpanKind.date), isEmpty);
    });

    test('nơi đứng trước giờ: "ở thư viện lúc 7 giờ tối" không nuốt giờ vào nơi', () {
      const t = 'họp nhóm ở thư viện lúc 7 giờ tối thứ 6';
      final r = q.parse(t, anchor);
      expect(r.location, 'thư viện');
      expect(r.start, DateTime(2026, 10, 16, 19));
    });
  });

  group('chữ từ giọng nói (V6) đi đúng đường của gõ nhanh', () {
    test('"thứ 6 này 7 giờ tối họp nhóm ở thư viện" (câu demo mục 14)', () {
      final r = q.parse('thứ 6 này 7 giờ tối họp nhóm ở thư viện', anchor);
      expect(r.start, DateTime(2026, 10, 16, 19));
      expect(r.kind, QuickKind.meeting);
      expect(r.location, 'thư viện');
    });

    test('giờ đọc bằng chữ và "rưỡi", "kém"', () {
      expect(q.parse('bảy giờ tối mai đi ăn', anchor).start, DateTime(2026, 10, 16, 19));
      expect(q.parse('chủ nhật 8 giờ rưỡi sáng đá bóng', anchor).start, DateTime(2026, 10, 18, 8, 30));
      expect(q.parse('thứ hai 7 giờ kém 15 học bù', anchor).start, DateTime(2026, 10, 19, 6, 45));
    });

    test('"ngày 20 tháng 10 lúc 19 giờ 30 phút"', () {
      expect(q.parse('ngày 20 tháng 10 lúc 19 giờ 30 phút xem phim', anchor).start, DateTime(2026, 10, 20, 19, 30));
    });
  });
}
