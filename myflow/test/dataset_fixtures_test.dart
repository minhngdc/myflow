// Chữ chép lại từ ảnh mẫu trong docs/dataset (theo thứ tự dòng như ML Kit trả về), để kiểm bộ phân loại và
// bộ đọc ngày giờ trên chữ thật mà không cần chạy OCR. Nhãn đối chiếu nằm trong docs/dataset/labels.csv.
import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/change_reconciler.dart';
import 'package:myflow/domain/doc_classifier.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

const tkb01 = '''Thời khóa biểu
Trường Đại học Kinh tế A
Họ và tên:
Lớp: Kinh tế 1A
Học kỳ: 1 (Năm học 2026 - 2027)
THỜI KHÓA BIỂU HỌC KỲ 1 - NĂM HỌC 2026-2027
Tiết Thứ 2 Thứ 3 Thứ 4 Thứ 5 Thứ 6 Thứ 7
1 07:00 - 08:30
Tiếng Anh 2 C2-301 (1-15)
Quản trị học A3-401 (1-15)
Marketing căn bản C2-204 (1-15)
Xác suất thống kê A3-401 (1-15)
4 13:00 - 14:30
Kinh tế lượng B1-305 (1-15)
Tài chính DN B2-402 (1-15)
Phân tích dữ liệu C1-201 (1-15)
Ghi chú: (1-15): Tuần học
Lịch học có thể thay đổi theo thông báo của Nhà trường.''';

const exam01 = '''Thông tin học vụ
LỊCH THI GIỮA KỲ HỌC KỲ 1 - NĂM HỌC 2026-2027
Trường Đại học Kinh tế A
STT Môn thi Ngày thi Thứ Giờ thi Ca thi Phòng SBD
1 Kinh tế lượng 06/11/2026 Thứ 6 07:30 Ca 1 A1-302 24******
2 Xác suất thống kê 07/11/2026 Thứ 7 07:30 Ca 1 B1-305 24******
3 Marketing căn bản 12/11/2026 Thứ 5 13:00 Ca 3 B2-405 24******
Lưu ý: Sinh viên có mặt trước giờ thi 15 phút.''';

const exam02 = '''Lớp Kinh tế lượng K46 – Nhóm học tập
Hôm nay, 08:05
Cô Nguyễn Minh Anh
Lịch thi giữa kỳ HK1 (2026–2027), cả lớp lưu ý:
• Kinh tế lượng – T6 06/11 – 07:30 – A1-302
• Xác suất thống kê – T7 07/11 – 07:30 – B1-305
• Marketing căn bản – T5 12/11 – 13:00 – B2-405
Mang theo thẻ sinh viên, có mặt trước giờ thi 15 phút.
Thứ Bảy 14/11 thi hai môn luôn hả cô?''';

const change04 = '''Lớp Kinh tế lượng K46 – Nhóm học tập
Hôm nay, 08:45
Cô Nguyễn Minh Anh
Thông báo:
Ngày 21/10/2026 (thứ Tư) môn Marketing căn bản nghỉ học.
Học bù vào thứ Bảy 24/10/2026, 07:30 – 09:45, phòng C1-205.
Mọi người lưu ý và cập nhật lại lịch nhé!
Môn này nghỉ đúng không ạ?''';

const change05 = '''Lớp Kinh tế lượng K46 – Nhóm học tập
Cô Nguyễn Minh Anh
Cả lớp lưu ý:
Môn Tài chính doanh nghiệp tuần này sẽ chuyển từ Thứ Ba 27/10/2026 sang Thứ Năm 29/10/2026.
Giờ học vẫn giữ nguyên tiết 4 – 6 (13:00 – 18:00).
Phòng B2-402 không thay đổi.
Mọi người cập nhật lại lịch nhé.
Vậy là học thứ Năm đúng không ạ?''';

const deadline02 = '''Hệ thống học tập trực tuyến
Trang chủ › Bài tập
DANH SÁCH BÀI TẬP CẦN NỘP
Danh sách các bài tập và hạn nộp theo từng môn học. Vui lòng hoàn thành đúng thời hạn.
Môn học Bài tập Hạn nộp Trạng thái Thao tác
Kinh tế lượng Bài tập nhóm 2 – Phân tích hồi quy 18/10/2026 – 23:59 Chưa nộp Xem chi tiết
Phân tích dữ liệu Bài thực hành Python số 3 21/10/2026 – 23:59 Chưa nộp Xem chi tiết
Marketing căn bản Bài cá nhân 1 22/10/2026 – 23:59 Đã mở Xem chi tiết''';

void main() {
  final classifier = DocClassifier();

  test('tkb_01: thời khoá biểu dạng lưới', () {
    expect(classifier.classify(tkb01).type, DocType.timetable);
  });

  test('exam_01 và exam_02: lịch thi dạng bảng và dạng tin nhắn', () {
    expect(classifier.classify(exam01).type, DocType.exam);
    expect(classifier.classify(exam02).type, DocType.exam);
  });

  test('change_04 và change_05: nghỉ + học bù, dời ngày', () {
    expect(classifier.classify(change04).type, DocType.change);
    expect(classifier.classify(change05).type, DocType.change);
  });

  test('deadline_02: danh sách bài tập trên LMS', () {
    expect(classifier.classify(deadline02).type, DocType.deadline);
  });

  test('change_04: tách hai thay đổi, học bù đọc đúng ngày giờ và phòng', () {
    final notices = ChangeReconciler().parseNotices(change04, DateTime(2026, 10, 19, 8, 45), VnDateTimeParser());
    final cancel = notices.where((n) => n.action == ChangeAction.cancel).toList();
    final extra = notices.where((n) => n.action == ChangeAction.extra).toList();
    expect(cancel, isNotEmpty);
    expect(cancel.first.date, DateTime(2026, 10, 21));
    expect(extra.single.newStart, DateTime(2026, 10, 24, 7, 30));
    expect(extra.single.newEnd, DateTime(2026, 10, 24, 9, 45));
    expect(extra.single.newLocation, 'C1-205');
  });

  test('change_05: dời ngày "chuyển từ Thứ Ba 27/10 sang Thứ Năm 29/10", giữ giờ cũ', () {
    final r = ChangeReconciler();
    final notices = r.parseNotices(change05, DateTime(2026, 10, 26, 9, 12), VnDateTimeParser());
    final move = notices.firstWhere((n) => n.action == ChangeAction.move);
    expect(move.date, DateTime(2026, 10, 27));
    expect(move.newDate, DateTime(2026, 10, 29));
    final tcdn = CalEvent(
        id: 'tcdn',
        kind: EventKind.klass,
        title: 'Tài chính doanh nghiệp',
        location: 'B2-402',
        start: DateTime(2026, 10, 27, 13),
        end: DateTime(2026, 10, 27, 18));
    final o = Occurrence(tcdn, tcdn.start, tcdn.end, tcdn.location);
    expect(r.reconcile(move, [o]).accepted, isTrue);
    final x = r.toException(move, o, id: 'x');
    expect(x.originalDate, DateTime(2026, 10, 27));
    expect(x.newStart, DateTime(2026, 10, 29, 13));
    expect(x.newEnd, DateTime(2026, 10, 29, 18));
  });

  test('deadline_02: ngày giờ hạn đầu tiên đọc đúng', () {
    final w = VnDateTimeParser().parse('Bài tập nhóm 2 – Phân tích hồi quy 18/10/2026 – 23:59', DateTime(2026, 10, 15));
    expect(w.start, DateTime(2026, 10, 18, 23, 59));
  });

  test('exam_02: "T6 06/11" không ghi năm vẫn suy đúng năm học', () {
    final w = VnDateTimeParser().parse('Kinh tế lượng – T6 06/11 – 07:30 – A1-302', DateTime(2026, 10, 20, 8, 5));
    expect(w.start, DateTime(2026, 11, 6, 7, 30));
  });
}
