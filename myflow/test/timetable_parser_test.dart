import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/timetable_parser.dart';

void main() {
  test('đọc lưới thời khoá biểu: cột là thứ, ô có tên môn, tiết, phòng', () {
    final blocks = [
      const OcrBlock('Thứ 2', 80, 0, 120, 20),
      const OcrBlock('Thứ 3', 180, 0, 220, 20),
      const OcrBlock('Thứ 4', 280, 0, 320, 20),
      const OcrBlock('Thứ 5', 380, 0, 420, 20),
      const OcrBlock('Kinh tế lượng', 75, 40, 125, 55),
      const OcrBlock('Tiết 1-3', 80, 57, 120, 70),
      const OcrBlock('P. B1-305', 80, 72, 120, 85),
      const OcrBlock('Marketing', 280, 140, 320, 155),
      const OcrBlock('7:00 - 9:30', 278, 157, 322, 170),
    ];
    final slots = TimetableParser().parse(blocks);
    expect(slots.length, 2);
    expect(slots[0].weekday, 1);
    expect(slots[0].title, 'Kinh tế lượng');
    expect(slots[0].room, 'B1-305');
    expect(slots[0].startMin, 7 * 60);
    expect(slots[0].endMin, 9 * 60 + 30);
    expect(slots[1].weekday, 3);
    expect(slots[1].startMin, 7 * 60);
  });

  test('đọc bố cục danh sách: mỗi hàng một môn', () {
    final blocks = [
      const OcrBlock('Tài chính doanh nghiệp', 0, 0, 150, 15),
      const OcrBlock('Thứ 5', 160, 0, 200, 15),
      const OcrBlock('Tiết 7-9', 210, 0, 260, 15),
      const OcrBlock('N1-402', 270, 0, 320, 15),
    ];
    final slots = TimetableParser().parse(blocks);
    expect(slots.length, 1);
    expect(slots.first.weekday, 4);
    expect(slots.first.title, 'Tài chính doanh nghiệp');
    expect(slots.first.room, 'N1-402');
    expect(slots.first.startMin, 12 * 60 + 30);
  });

  // Bộ ảnh v3: toạ độ ước lượng từ ảnh thật (tâm x, tâm y), mỗi dòng ML Kit là một khối.
  OcrBlock k(String t, double cx, double cy, {double w = 110, double h = 24}) =>
      OcrBlock(t, cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2);
  String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  String slot(ClassSlot s) => '${s.weekday} ${s.title} ${hm(s.startMin)}-${hm(s.endMin)} ${s.room}';

  test('tkb_03: lưới Sáng/Chiều/Tối, tiết viết "T1–3", bảng giờ tiết in dưới ảnh, ô thiếu tiết, hai môn xếp dọc', () {
    final blocks = [
      k('Cổng sinh viên', 236, 105, w: 270),
      k('THỜI KHÓA BIỂU HỌC KỲ 1 · 2026–2027', 346, 250, w: 640),
      k('Tuần học: 08/09/2026 – 03/01/2027', 230, 290, w: 410),
      for (final (i, d) in ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'].indexed) k(d, 187.0 + i * 147.4, 393, w: 64),
      k('Sáng', 68, 538, w: 56), k('Chiều', 68, 846, w: 62), k('Tối', 68, 1088, w: 32),
      k('Quản trị', 187, 452, w: 84), k('học', 187, 480, w: 36), k('B1-201', 187, 507, w: 64), k('T1–3', 187, 532, w: 46),
      k('Tài chính', 334, 452, w: 94), k('doanh', 334, 480, w: 64), k('nghiệp', 334, 507, w: 68),
      k('B1-305', 334, 532, w: 64),
      k('Marketing', 482, 452, w: 106), k('căn bản', 482, 480, w: 78), k('N2-201', 482, 507, w: 70),
      k('T1–3', 482, 532, w: 46),
      k('Tiếng Anh', 187, 688, w: 106), k('thương mại', 187, 716, w: 118), k('N2-105', 187, 742, w: 70),
      k('T7–9', 187, 768, w: 46),
      k('Kinh tế', 629, 688, w: 72), k('lượng', 629, 716, w: 62), k('B1-305', 629, 742, w: 66), k('T7–9', 629, 768, w: 46),
      k('Kỹ năng', 629, 814, w: 84), k('thuyết trình', 629, 842, w: 120), k('N2-105', 629, 868, w: 70),
      k('T10–12', 629, 894, w: 64),
      k('Bảng giờ tiết: Tiết 1–3: 07:10–09:30 · Tiết 4–6: 09:45–12:00', 354, 1196, w: 612),
      k('Tiết 7–9: 12:45–15:05 · Tiết 10–12: 15:20–17:40', 285, 1233, w: 474),
      k('Trang chủ', 148, 1494, w: 108), k('Lịch học', 404, 1494, w: 92), k('Lịch thi', 645, 1494, w: 80),
      k('Cá nhân', 885, 1494, w: 90),
    ];
    final s = TimetableParser().parse(blocks);
    expect(s.map(slot), [
      '1 Quản trị học 07:10-09:30 B1-201',
      '1 Tiếng Anh thương mại 12:45-15:05 N2-105',
      '2 Tài chính doanh nghiệp 07:10-09:30 B1-305',
      '3 Marketing căn bản 07:10-09:30 N2-201',
      '4 Kinh tế lượng 12:45-15:05 B1-305',
      '4 Kỹ năng thuyết trình 15:20-17:40 N2-105',
    ]);
    final tcdn = s.firstWhere((x) => x.title.startsWith('Tài chính'));
    expect(tcdn.confidence, lessThan(0.6), reason: 'ô thiếu tiết vào hộp duyệt với độ tin cậy thấp');
    expect(tcdn.ask, isNotNull);
  });

  test('tkb_04: bảng tính ô gộp không ghi tiết, tiết suy từ cột tiết bên trái', () {
    final starts = ['07:00-07:50', '07:50-08:40', '08:40-09:30', '09:45-10:35', '10:35-11:25', '11:25-12:15',
      '13:00-13:50', '13:50-14:40', '14:40-15:30', '15:45-16:35'];
    final blocks = [
      k('THỜI KHÓA BIỂU HỌC KỲ 1 – NĂM HỌC 2026–2027', 798, 181, w: 712),
      k('Lớp: QT47A · Khoa Quản trị · Tuần học: 07/09/2026 – 19/12/2026 (15 tuần)', 798, 232, w: 760),
      k('Tiết', 153, 282, w: 40), k('Giờ', 337, 282, w: 40),
      for (final (i, d) in ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'].indexed) k(d, 521.0 + i * 184.2, 282, w: 60),
      for (var i = 0; i < 10; i++) ...[
        k('${i + 4}', 31, 341.0 + i * 56, w: 14),
        k('${i + 1}', 153, 341.0 + i * 56, w: 14),
        k(starts[i], 337, 341.0 + i * 56, w: 110),
      ],
      k('Nguyên lý kế', 521, 368, w: 130), k('toán', 521, 396, w: 48), k('A2.101', 521, 423, w: 64),
      k('Luật kinh doanh', 890, 382, w: 166), k('B3.204', 890, 409, w: 64),
      k('Hành vi tổ chức', 1258, 355, w: 160), k('A2.103', 1258, 381, w: 64),
      k('Giáo dục thể', 1442, 368, w: 130), k('chất', 1442, 396, w: 44), k('Sân tập C', 1442, 423, w: 88),
      k('Hành vi tổ chức', 706, 550, w: 160), k('A2.103', 706, 577, w: 64),
      k('Tin học ứng', 521, 704, w: 120), k('dụng', 521, 732, w: 50), k('Phòng máy 2', 521, 759, w: 116),
      k('Giao tiếp kinh', 1074, 704, w: 144), k('doanh', 1074, 732, w: 62), k('B3.101', 1074, 759, w: 64),
      k('TKB HK1', 93, 997, w: 86), k('Ghi chú', 246, 997, w: 76),
    ];
    final s = TimetableParser().parse(blocks);
    expect(s.map(slot), [
      '1 Nguyên lý kế toán 07:00-09:30 A2.101',
      '1 Tin học ứng dụng 13:00-15:30 Phòng máy 2',
      '2 Hành vi tổ chức 09:45-12:15 A2.103',
      '3 Luật kinh doanh 07:00-09:30 B3.204',
      '4 Giao tiếp kinh doanh 13:00-15:30 B3.101',
      '5 Hành vi tổ chức 07:00-08:40 A2.103',
      '6 Giáo dục thể chất 07:00-09:30 Sân tập C',
    ]);
    expect(s.every((x) => x.ask != null), isTrue, reason: 'tiết đoán theo vị trí thì hỏi lại');
  });

  test('tkb_05: ảnh chụp giấy nghiêng, "Tiết 2–3", "P.A1-301", "P.máy 3", "Sân E", giờ tiết in dưới bảng', () {
    final blocks = [
      k('THỜI KHÓA BIỂU HỌC KỲ 1 (2026 – 2027)', 590, 238, w: 660),
      k('Lớp: KT25A · Học từ tuần 1 đến tuần 15', 590, 275, w: 420),
      k('Buổi', 208, 322, w: 52),
      for (final (i, d) in ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7'].indexed) k(d, 327.0 + i * 127, 327.0 + i * 4.4, w: 64),
      k('Sáng', 201, 483, w: 56), k('Chiều', 188, 755, w: 62),
      k('Giải tích', 322, 442, w: 96), k('1', 322, 472, w: 14), k('Tiết 1–3', 322, 503, w: 80),
      k('P.A1-301', 322, 531, w: 92),
      k('Triết học', 582, 436, w: 96), k('Mác–', 582, 466, w: 52), k('Lênin', 582, 496, w: 60),
      k('Tiết 1–3', 582, 526, w: 80), k('P.A1-205', 582, 555, w: 92),
      k('Giải tích', 830, 462, w: 96), k('1', 830, 491, w: 14), k('Tiết 2–3', 830, 520, w: 80),
      k('P.A1-301', 830, 549, w: 92),
      k('Giáo dục', 957, 466, w: 92), k('thể chất', 957, 496, w: 86), k('Tiết 1–3', 957, 525, w: 80),
      k('Sân E', 957, 553, w: 56),
      k('Tin học', 438, 719, w: 80), k('đại cương', 438, 750, w: 104), k('Tiết 6–8', 438, 780, w: 80),
      k('P.máy 3', 438, 808, w: 80),
      k('Tiếng', 691, 727, w: 64), k('Anh 1', 691, 757, w: 64), k('Tiết 5–6', 691, 787, w: 80),
      k('P.C1-102', 691, 816, w: 92),
      k('Giờ học các tiết: Tiết 1: 07:00–07:50 · Tiết 2: 07:50–08:40 · Tiết 3: 08:40–09:30 · Tiết', 552, 950, w: 860),
      k('4: 09:40–10:30', 195, 975, w: 150),
      k('Tiết 5: 12:30–13:20 · Tiết 6: 13:20–14:10 · Tiết 7: 14:10–15:00 · Tiết 8: 15:10–16:00', 540, 1030, w: 840),
      k('TP. Hồ Chí Minh, ngày 28 tháng 8 năm 2026', 768, 1105, w: 430),
    ];
    final s = TimetableParser().parse(blocks);
    expect(s.map(slot), [
      '1 Giải tích 1 07:00-09:30 A1-301',
      '2 Tin học đại cương 13:20-16:00 Phòng máy 3',
      '3 Triết học Mác–Lênin 07:00-09:30 A1-205',
      '4 Tiếng Anh 1 12:30-14:10 C1-102',
      '5 Giải tích 1 07:50-09:30 A1-301',
      '6 Giáo dục thể chất 07:00-09:30 Sân E',
    ]);
  });
}
