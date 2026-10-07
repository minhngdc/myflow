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
}
