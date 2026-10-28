// Bộ ảnh mẫu v3 (docs/dataset/label, 22/10/2026): chữ chép lại từ ảnh theo thứ tự dòng ML Kit trả về,
// kỳ vọng lấy từ labels.csv. Kiểm bộ phân loại và bộ hiểu tài liệu trên chữ thật mà không cần chạy OCR.
import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/change_reconciler.dart';
import 'package:myflow/domain/doc_classifier.dart';
import 'package:myflow/domain/doc_understanding.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/occurrence.dart';
import 'package:myflow/domain/period_table.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

class Fixture {
  const Fixture(this.file, this.type, this.anchor, this.text);
  final String file;
  final DocType type;
  final DateTime anchor;
  final String text;
}

final fixtures = <Fixture>[
  Fixture('exam_04.png', DocType.exam, DateTime(2026, 10, 6, 16, 40), '''16:40
Cổng sinh viên
Tổng quan
Thời khóa biểu
Lịch thi
THÔNG BÁO LỊCH THI GIỮA KỲ – HỌC KỲ 1
Năm học 2026–2027 · Đăng ngày 05/10/2026
Sinh viên:
Lớp: Kinh tế 2B
Môn thi Ngày thi Giờ thi Phòng SBD
Kinh tế lượng Thứ Bảy 17/10/2026 08:00 – 09:30 A.116
Quản trị học Thứ Bảy 24/10/2026 08:00 – 09:30 A.116
Marketing căn bản Thứ Bảy 24/10/2026 13:00 – 14:30 A.204
Lưu ý:
• Sinh viên có mặt trước giờ thi 15 phút.
• Mang thẻ sinh viên; không mang tài liệu vào phòng thi.
• Mọi thay đổi sẽ được thông báo trên cổng sinh viên.
Trang chủ
Lịch học
Lịch thi
Cá nhân'''),
  Fixture('exam_05.png', DocType.exam, DateTime(2026, 10, 12, 20, 31), '''20:31
Lịch thi cuối kỳ HK1 2026–2027 – Lớp QT47A (dự
kiến)
Hộp thư đến
PĐ
Phòng Đào tạo – Khoa Quản trị
đến tôi, QT47A
12/10/2026
10:05
Chào các bạn lớp QT47A,
Khoa gửi các bạn lịch thi cuối kỳ dự kiến của học kỳ 1 năm học
2026–2027:
1. Nguyên lý kế toán – 7h30 thứ Hai, 21/12/2026 – phòng A2.101
2. Hành vi tổ chức – 13h30 thứ Tư, 23/12/2026 – phòng A2.103
3. Luật kinh doanh – 9:00 thứ Sáu, 25/12/2026 – phòng B3.204
4. Tin học ứng dụng – 7h30 thứ Bảy, 26/12/2026 – Phòng máy 2
Các bạn có mặt trước giờ thi 15 phút và mang theo thẻ sinh viên.
Trân trọng,
Phòng Đào tạo
Trả lời
Chuyển tiếp'''),
  Fixture('deadline_08.png', DocType.deadline, DateTime(2026, 10, 14, 20, 41), '''20:41
Nhóm lớp KTL – HK1 2026
46 thành viên
Thứ Tư, 14/10/2026
QK
Quốc Khánh (Lớp trưởng)
@Cả lớp Bài tập KTL chương 4 nộp trước 23h59
CN này nha mọi người. Nộp file PDF lên LMS. 20:36
TV
Thảo Vy
Chương 4 hay chương 5 vậy bạn? 20:37
QK
Quốc Khánh (Lớp trưởng)
Chương 4 nha, hồi quy bội đó 20:38
GB
Gia Bảo
Thầy có gia hạn không bạn? 20:39
QK
Quốc Khánh (Lớp trưởng)
Không nha, 23h59 CN là chốt, trễ trừ điểm 20:40
BN
Bảo Ngọc
Ok bạn, cảm ơn nha 20:41
Nhập tin nhắn...'''),
  Fixture('deadline_09.png', DocType.deadline, DateTime(2026, 10, 21, 9, 30), '''09:30
[Marketing căn bản] Nhắc nộp báo cáo nhóm và
slide
Hộp thư đến
HH
Cô Hoàng Thu Hiền
đến MKT-K46
21/10/2026
09:12
Chào các nhóm,
Cô nhắc các nhóm hai mốc nộp của môn Marketing căn bản:
1. Báo cáo nhóm: nộp bằng cách trả lời email này, hạn chót 17h00
thứ Sáu 30/10/2026. Bài nộp sau thời điểm này bị trừ 20%
điểm.
2. Slide thuyết trình: gửi trước 08h00 sáng thứ Hai 02/11/2026.
Mỗi nhóm thuyết trình 10 phút.
Nhóm nào cần hỗ trợ thì liên hệ cô trước hạn nhé.
Thân,
Cô Hiền
Trả lời
Chuyển tiếp'''),
  Fixture('ticket_01.png', DocType.ticket, DateTime(2026, 10, 12, 17, 46), '''17:46 4G 58%
Vé của tôi
Mưa Trên Phố Cũ
Phim tâm lý · 118 phút · T13
Rạp
Rạp Sao Mai – Quận 3
Suất chiếu
19:30
Ghế
H7, H8
Phòng chiếu
Rạp 4
Ngày
Thứ Bảy, 17/10/2026
Mã vé
SM4829K
SM4829K
Đưa mã QR cho nhân viên soát vé'''),
  Fixture('ticket_02.png', DocType.ticket, DateTime(2026, 10, 20, 19, 20), '''19:20
XE HOA MAI
Xác nhận đặt vé thành công
TP. Hồ Chí Minh
Đà Lạt
Mã đặt chỗ
HM7K29Q
Số ghế
A12, A13
Giờ khởi hành
21:30
Ngày
Thứ Sáu, 30/10/2026
Điểm đón
Văn phòng Hoa Mai, 12 đường Số 5
Dự kiến đến
04:30 ngày 31/10/2026
Vui lòng có mặt tại điểm đón trước giờ khởi hành 30 phút (lúc 21:00).
Xuất trình mã đặt chỗ cho nhân viên.
Hotline hỗ trợ: 1900 · Đổi/hủy vé trước 24 giờ'''),
  Fixture('ticket_03.png', DocType.ticket, DateTime(2026, 11, 7, 4, 41), '''04:41
Thẻ lên máy bay
MÂY XANH AIRWAYS
Vé điện tử
SGN
HAN
Hồ Chí Minh
Hà Nội
Chuyến bay
MX214
Ngày
07/11/2026
Thứ
Thứ Bảy
Giờ khởi hành
06:15
Lên máy bay
05:35
Cổng
12
Ghế
14C
Mã đặt chỗ
K7M2QX
Hành khách
K7M2QX · MX214 · 07NOV
Đến sân bay trước giờ khởi hành 90 phút'''),
  Fixture('ticket_04.png', DocType.ticket, DateTime(2026, 11, 1, 16, 5), '''16:05 4G 80%
Vé điện tử
LIVE CONCERT
ĐÊM NHẠC
CUỐI THU
Trung tâm Văn hóa Hoa Phượng
Ngày
Thứ Bảy, 14/11/2026
Cửa mở
18:00
Bắt đầu
19:00
Khu
B · Hàng 5
Ghế
12
CN-5530-8841 · 1 NGƯỜI'''),
  Fixture('ticket_05.png', DocType.ticket, DateTime(2026, 10, 20, 21, 12), '''21:12
Đặt phòng của tôi
Đặt phòng thành công · Mã đặt phòng BX-58213947
Khách sạn Biển Xanh
Vũng Tàu · Deluxe hướng biển · 2 khách
Nhận phòng
Thứ Sáu
20/11/2026
từ 14:00
Trả phòng
Chủ Nhật
22/11/2026
trước 12:00
Số đêm
2 đêm · 1 phòng
Khách đặt
Miễn phí hủy phòng trước 12:00 ngày 18/11/2026. Sau thời điểm này sẽ
tính phí đêm đầu tiên.'''),
  Fixture('delivery_01.png', DocType.delivery, DateTime(2026, 10, 15, 12, 20), '''12:20 4G 66%
Chi tiết đơn hàng
Đang giao hàng
Dự kiến giao hôm nay, Thứ Năm 15/10
khung giờ 15:30 – 17:30
Tai nghe không dây Bluetooth
Đen · x1
Cửa hàng
Đơn vị vận chuyển
Mã vận đơn
Chợ Sen – Mall
Giao Nhanh Express
GN
Hành trình đơn hàng
Shipper đang trên đường giao
15/10/2026 · 12:05
Đơn hàng đã đến bưu cục Quận 3
15/10/2026 · 07:48
Đơn hàng đã rời kho phân loại
14/10/2026 · 22:30
Người bán đã giao cho đơn vị vận chuyển
14/10/2026 · 16:15'''),
  Fixture('delivery_02.png', DocType.delivery, DateTime(2026, 10, 22, 8, 5), '''08:05
GN
GiaoNhanh
Tin nhắn SMS
Thứ Năm, 22/10/2026
[GiaoNhanh] Don hang GN88 cua ban se duoc
giao HOM NAY 22/10 trong khung gio 14:00-16:00.
Shipper Tran V. A, SDT 09. Vui long giu may.
Neu vang mat don se duoc giao lai vao ngay mai.
08:02
Tin nhắn văn bản'''),
  Fixture('delivery_03.png', DocType.delivery, DateTime(2026, 10, 21, 10, 42), '''10:42 4G 66%
10:42
Thứ Tư, 21 tháng 10
Tủ Nhận Hàng Sen
10:41
Bưu kiện đã đến tủ A07
Bưu kiện của bạn đang ở tủ A07, tòa B tầng trệt. Vui lòng nhận trước
20:00 ngày 24/10/2026, quá hạn bưu kiện sẽ được hoàn về kho. Mã
mở tủ:
Tin nhanh 24h
10:15
Giá vàng trong nước đi ngang
Giá vàng miếng được niêm yết ổn định trong phiên sáng nay...
Trò chơi Ghép Hình
09:30
Phần thưởng hằng ngày đang chờ bạn
Mở trò chơi để nhận 50 xu.'''),
  Fixture('bill_01.png', DocType.bill, DateTime(2026, 10, 5, 18, 22), '''18:22 4G 73%
Hóa đơn điện
Điện lực Nam Thành
Hóa đơn tiền điện kỳ 09/2026
842.300 đ
Chưa thanh toán
Kỳ cước
01/09/2026 – 30/09/2026
Ngày phát hành
05/10/2026
Hạn thanh toán
25/10/2026
Mã khách hàng
PE
Quá hạn thanh toán, Điện lực sẽ tạm ngừng cấp điện từ 30/10/2026 nếu
chưa nhận được thanh toán.
Thanh toán ngay'''),
  Fixture('bill_02.png', DocType.bill, DateTime(2026, 10, 21, 11, 30), '''11:30
ĐL
Điện lực Nam Thành
Thông báo · 21/10/2026
THÔNG BÁO
Tạm ngừng cung cấp điện để bảo trì lưới điện
Thời gian
Từ 07:30 đến 11:30
Thứ Tư, ngày 28/10/2026
Khu vực
Các hẻm số 12 đến 40 đường Hoa Lan, Phường 5
Điện lực xin lỗi Quý khách hàng vì sự bất tiện này. Thời gian có thể thay đổi
tùy điều kiện thi công; nếu có thay đổi chúng tôi sẽ thông báo lại.
Thích
Bình luận
Chia sẻ'''),
  Fixture('appointment_01.png', DocType.appointment, DateTime(2026, 10, 14, 8, 55), '''08:55
NK
NHAKHOAVIET
Tin nhắn SMS
Thứ Tư, 14/10/2026
[Nha khoa Việt] Nhắc lịch hẹn: Quý khách có lịch
KHÁM RĂNG lúc 07:30 Thứ Bảy 17/10/2026 (dự kiến
90 phút) tại Nha khoa Việt – CS Quận 3, tầng 2. Vui
lòng đến sớm 10 phút. Cần đổi lịch xin gọi hotline 1900
.
08:41
Tin nhắn văn bản'''),
  Fixture('appointment_02.png', DocType.appointment, DateTime(2026, 10, 21, 7, 48), '''07:48
AP
Phòng khám Đa khoa An Phúc
Tài khoản chính thức
Thứ Tư, 21/10/2026 · 07:45
NHẮC LỊCH KHÁM
Ngày khám
Thứ Sáu, 30/10/2026
Giờ hẹn
14:30
Dự kiến
30 phút
Nơi khám
Khoa Nội tổng quát – Phòng 204, tầng 2
Quý khách đến trước giờ hẹn 15 phút và mang theo sổ khám bệnh. Cần đổi
lịch xin nhắn lại trước 24 giờ.
Đổi lịch
Xác nhận'''),
  Fixture('appointment_03.png', DocType.appointment, DateTime(2026, 10, 22, 9, 0), '''PHÒNG KHÁM TAI MŨI HỌNG BÌNH AN
Khoa Khám bệnh · Tầng 1
PHIẾU HẸN TÁI KHÁM
Họ tên:
Ngày hẹn: 05/11/2026 (Thứ Năm)
Buổi: Sáng – đến sau 7h30
Phòng khám số: 112
Mang theo phiếu hẹn này và đơn thuốc cũ khi đến tái khám.
Bác sĩ khám'''),
  Fixture('invite_01.png', DocType.invite, DateTime(2026, 10, 20, 10, 0), '''TRÂN TRỌNG KÍNH MỜI
Quý khách đến dự Lễ Thành Hôn của hai chúng tôi
Quốc Bảo
&
Thanh Mai
Tiệc cưới được tổ chức vào lúc
17:30
Chủ Nhật, ngày 15.11.2026
(Nhằm ngày 07 tháng 10 năm Bính Ngọ)
Tại Trung tâm Tiệc cưới Hoa Hồng
Sảnh Mẫu Đơn · 45 đường Hoa Lan
Đón khách từ 17:00
Sự hiện diện của Quý khách là niềm vinh hạnh của gia đình
chúng tôi'''),
  Fixture('invite_02.png', DocType.invite, DateTime(2026, 10, 12, 19, 52), '''19:52
Hội 12A5 – Cấp 3
18 thành viên
Thứ Hai, 12/10/2026
MH
Mai Hương
Mọi người ơi, sinh nhật Hằng nè 🎂 19:40
Sinh nhật Hằng
CN này, 6h chiều, Nhà hàng Sen Vàng
Ăn tới khoảng 9h tối nha 19:41
ĐK
Đăng Khoa
Có mặt! Mình đi nha 19:43
NT
Ngọc Trâm
6h chiều CN đúng không bạn? Mình đi trễ chút
19:45
MH
Mai Hương
Ừ 18h nha, trễ cũng không sao 19:46
HẰ
Hằng
Cảm ơn mọi người nhiều nha, nhớ đến đủ đó 19:50
Nhập tin nhắn...'''),
  Fixture('invite_03.png', DocType.invite, DateTime(2026, 10, 21, 9, 0), '''TRƯỜNG ĐẠI HỌC KINH TẾ A
TP. Hồ Chí Minh,
KHOA QUẢN TRỊ
ngày 20 tháng 10 năm 2026
Số: 45/GM-KQT
GIẤY MỜI
Kính mời: Sinh viên khóa K46 ngành Quản trị.
Tham dự: Buổi gặp mặt định hướng thực tập doanh nghiệp học kỳ
1 năm học 2026–2027.
Thời gian: 8 giờ 00 phút, thứ Bảy, ngày 14 tháng 11 năm 2026.
Địa điểm: Hội trường B1-201.
Đề nghị sinh viên có mặt trước giờ bắt đầu 15 phút, mang theo thẻ
sinh viên và mặc trang phục lịch sự.
Trân trọng kính mời.
TRƯỞNG KHOA'''),
];

Fixture fx(String file) => fixtures.firstWhere((f) => f.file == file);

/// Bảng tiết UEH mẫu (giống tkb_03): tiết 1–3 07:10–09:30, 4–6 09:45–12:00, 7–9 12:45–15:05, 10–12 15:20–17:40.
PeriodTable uehPeriods() {
  final starts = [430, 480, 530, 585, 630, 675, 765, 810, 855, 920, 965, 1010];
  final ends = [475, 525, 570, 630, 675, 720, 810, 855, 905, 965, 1010, 1060];
  return PeriodTable([for (var i = 0; i < 12; i++) [starts[i], ends[i]]]);
}

void main() {
  final classifier = DocClassifier();
  final du = DocUnderstanding(VnDateTimeParser());
  List<DocItem> run(String file) {
    final f = fx(file);
    return du.extract(text: f.text, type: f.type, anchor: f.anchor);
  }

  group('phân loại 8 loại ảnh trên chữ thật', () {
    for (final f in fixtures) {
      test(f.file, () => expect(classifier.classify(f.text).type, f.type));
    }
  });

  group('lịch thi và danh sách hạn: nhiều mục mỗi ảnh', () {
    test('exam_04: bảng 3 môn, đủ giờ kết thúc và phòng', () {
      final xs = run('exam_04.png');
      expect(xs.length, 3);
      expect(xs.map((x) => x.title), ['Kinh tế lượng', 'Quản trị học', 'Marketing căn bản']);
      expect(xs[0].start, DateTime(2026, 10, 17, 8));
      expect(xs[0].end, DateTime(2026, 10, 17, 9, 30));
      expect(xs[0].location, 'A.116');
      expect(xs[2].start, DateTime(2026, 10, 24, 13));
      expect(xs[2].location, 'A.204');
      expect(xs.every((x) => x.kind == EventKind.exam), isTrue);
    });

    test('exam_05: email văn xuôi, giờ viết 7h30 / 13h30 / 9:00', () {
      final xs = run('exam_05.png');
      expect(xs.map((x) => x.title),
          ['Nguyên lý kế toán', 'Hành vi tổ chức', 'Luật kinh doanh', 'Tin học ứng dụng']);
      expect(xs.map((x) => x.start), [
        DateTime(2026, 12, 21, 7, 30),
        DateTime(2026, 12, 23, 13, 30),
        DateTime(2026, 12, 25, 9),
        DateTime(2026, 12, 26, 7, 30),
      ]);
      expect(xs.map((x) => x.location), ['A2.101', 'A2.103', 'B3.204', 'Phòng máy 2']);
    });

    test('deadline_08: "23h59 CN này" neo theo ngày ngăn cách trong ảnh, bỏ câu hỏi và tin nhắc lại', () {
      final xs = run('deadline_08.png');
      expect(xs.length, 1);
      expect(xs.single.title, 'Bài tập KTL chương 4');
      expect(xs.single.start, DateTime(2026, 10, 18, 23, 59));
      expect(xs.single.kind, EventKind.deadline);
    });

    test('deadline_09: hai mốc trong một email, có tên môn', () {
      final xs = run('deadline_09.png');
      expect(xs.map((x) => x.title), ['Marketing căn bản – Báo cáo nhóm', 'Marketing căn bản – Slide thuyết trình']);
      expect(xs.map((x) => x.start), [DateTime(2026, 10, 30, 17), DateTime(2026, 11, 2, 8)]);
    });
  });

  group('ảnh đời sống', () {
    test('ticket_01: vé phim, giờ suất chiếu, thời lượng 118 phút, rạp + phòng chiếu', () {
      final x = run('ticket_01.png').single;
      expect(x.title, 'Xem phim Mưa Trên Phố Cũ');
      expect(x.start, DateTime(2026, 10, 17, 19, 30));
      expect(x.end, DateTime(2026, 10, 17, 21, 28));
      expect(x.location, 'Rạp Sao Mai – Quận 3 – Rạp 4');
      expect(x.kind, EventKind.event);
    });

    test('ticket_01 khi ML Kit trả theo hàng (nhãn, nhãn, giá trị, giá trị)', () {
      final x = du
          .extract(
              text: 'Mưa Trên Phố Cũ\nPhim tâm lý · 118 phút · T13\nRạp\nPhòng chiếu\nRạp Sao Mai – Quận 3\nRạp 4\n'
                  'Suất chiếu\nNgày\n19:30\nThứ Bảy, 17/10/2026',
              type: DocType.ticket,
              anchor: DateTime(2026, 10, 12, 17, 46))
          .single;
      expect(x.start, DateTime(2026, 10, 17, 19, 30));
      expect(x.location, 'Rạp Sao Mai – Quận 3 – Rạp 4');
    });

    test('ticket_02: vé xe đi Đà Lạt thành chuyến đi, giờ khởi hành (không lấy giờ đón 21:00)', () {
      final x = run('ticket_02.png').single;
      expect(x.kind, EventKind.trip);
      expect(x.place, 'Đà Lạt');
      expect(x.title, 'Xe khách đi Đà Lạt');
      expect(x.start, DateTime(2026, 10, 30, 21, 30));
      expect(x.end, DateTime(2026, 10, 31, 4, 30));
      expect(x.location, 'Văn phòng Hoa Mai, 12 đường Số 5');
    });

    test('ticket_03: thẻ lên máy bay, giờ khởi hành (không lấy giờ lên máy bay), đi Hà Nội', () {
      final x = run('ticket_03.png').single;
      expect(x.kind, EventKind.trip);
      expect(x.place, 'Hà Nội');
      expect(x.title, 'Chuyến bay MX214 đi Hà Nội');
      expect(x.start, DateTime(2026, 11, 7, 6, 15));
      expect(x.location, 'Cổng 12');
    });

    test('ticket_04: đêm nhạc, lấy giờ bắt đầu chứ không lấy giờ mở cửa', () {
      final x = run('ticket_04.png').single;
      expect(x.title, 'Đêm Nhạc Cuối Thu');
      expect(x.start, DateTime(2026, 11, 14, 19));
      expect(x.location, 'Trung tâm Văn hóa Hoa Phượng');
    });

    test('ticket_05: đặt phòng nhiều ngày + hạn huỷ miễn phí', () {
      final xs = run('ticket_05.png');
      expect(xs.length, 2);
      final stay = xs.first;
      expect(stay.kind, EventKind.trip);
      expect(stay.place, 'Vũng Tàu');
      expect(stay.title, 'Khách sạn Biển Xanh – nhận phòng');
      expect(stay.start, DateTime(2026, 11, 20, 14));
      expect(stay.end, DateTime(2026, 11, 22, 12));
      final cancel = xs.last;
      expect(cancel.kind, EventKind.deadline);
      expect(cancel.start, DateTime(2026, 11, 18, 12));
      expect(cancel.title, contains('huỷ miễn phí'));
    });

    test('delivery_01: khung giờ giao hôm nay, bỏ các mốc hành trình', () {
      final x = run('delivery_01.png').single;
      expect(x.title, 'Giao hàng: Tai nghe không dây Bluetooth');
      expect(x.start, DateTime(2026, 10, 15, 15, 30));
      expect(x.end, DateTime(2026, 10, 15, 17, 30));
    });

    test('delivery_02: SMS không dấu "HOM NAY 22/10", không lấy "giao lại vào ngày mai"', () {
      final x = run('delivery_02.png').single;
      expect(x.start, DateTime(2026, 10, 22, 14));
      expect(x.end, DateTime(2026, 10, 22, 16));
    });

    test('delivery_03: tủ nhận hàng thành hạn nhận, bỏ thông báo nhiễu', () {
      final x = run('delivery_03.png').single;
      expect(x.kind, EventKind.deadline);
      expect(x.title, 'Nhận bưu kiện tại tủ A07');
      expect(x.start, DateTime(2026, 10, 24, 20));
    });

    test('bill_01: hạn thanh toán (không có giờ → cuối ngày), không nhầm với ngày phát hành', () {
      final x = run('bill_01.png').single;
      expect(x.kind, EventKind.deadline);
      expect(x.title, 'Thanh toán hóa đơn tiền điện kỳ 09/2026');
      expect(x.start, DateTime(2026, 10, 25, 23, 59));
    });

    test('bill_02: cắt điện có khoảng giờ và khu vực', () {
      final x = run('bill_02.png').single;
      expect(x.title, 'Tạm ngừng cấp điện');
      expect(x.start, DateTime(2026, 10, 28, 7, 30));
      expect(x.end, DateTime(2026, 10, 28, 11, 30));
      expect(x.location, 'Các hẻm số 12 đến 40 đường Hoa Lan, Phường 5');
    });

    test('appointment_01: SMS khám răng, dự kiến 90 phút, nơi khám', () {
      final x = run('appointment_01.png').single;
      expect(x.title, 'Khám răng – Nha khoa Việt');
      expect(x.start, DateTime(2026, 10, 17, 7, 30));
      expect(x.end, DateTime(2026, 10, 17, 9));
      expect(x.location, 'Nha khoa Việt – CS Quận 3, tầng 2');
    });

    test('appointment_02: thẻ nhắc lịch khám dạng nhãn – giá trị', () {
      final x = run('appointment_02.png').single;
      expect(x.title, 'Khám bệnh – Phòng khám Đa khoa An Phúc');
      expect(x.start, DateTime(2026, 10, 30, 14, 30));
      expect(x.end, DateTime(2026, 10, 30, 15));
      expect(x.location, 'Khoa Nội tổng quát – Phòng 204, tầng 2');
    });

    test('appointment_03: phiếu giấy chỉ ghi buổi sáng, đến sau 7h30 → hỏi lại giờ', () {
      final x = run('appointment_03.png').single;
      expect(x.start, DateTime(2026, 11, 5, 7, 30));
      expect(x.approximate, isTrue);
      expect(x.ask, isNotNull);
      expect(x.confidence, lessThan(0.75));
      expect(x.location, 'Phòng khám số 112');
    });

    test('invite_01: thiệp cưới, ngày 15.11.2026 (không lấy ngày âm, không lấy giờ đón khách)', () {
      final x = run('invite_01.png').single;
      expect(x.title, 'Tiệc cưới');
      expect(x.start, DateTime(2026, 11, 15, 17, 30));
      expect(x.location, 'Trung tâm Tiệc cưới Hoa Hồng · Sảnh Mẫu Đơn · 45 đường Hoa Lan');
    });

    test('invite_02: "CN này, 6h chiều" neo theo ngày tin nhắn, ăn tới 9h tối', () {
      final x = run('invite_02.png').single;
      expect(x.title, 'Sinh nhật Hằng');
      expect(x.start, DateTime(2026, 10, 18, 18));
      expect(x.end, DateTime(2026, 10, 18, 21));
      expect(x.location, 'Nhà hàng Sen Vàng');
    });

    test('invite_03: giấy mời "8 giờ 00 phút … ngày 14 tháng 11 năm 2026", không lấy ngày ký giấy', () {
      final x = run('invite_03.png').single;
      expect(x.title, 'Buổi gặp mặt định hướng thực tập doanh nghiệp');
      expect(x.start, DateTime(2026, 11, 14, 8));
      expect(x.location, 'Hội trường B1-201');
    });
  });

  group('đổi thì sửa (cap_kiem_tra.csv)', () {
    // Thế giới D (tkb_03): Kinh tế lượng thứ Năm tiết 7–9 B1-305, Kỹ năng thuyết trình thứ Năm tiết 10–12.
    CalEvent weekly(String id, String title, int weekday, int sMin, int eMin, String room) {
      final day = DateTime(2026, 9, 7 + weekday - 1);
      return CalEvent(
          id: id,
          kind: EventKind.klass,
          title: title,
          location: room,
          start: day.add(Duration(minutes: sMin)),
          end: day.add(Duration(minutes: eMin)),
          weekly: true,
          until: DateTime(2027, 1, 3));
    }

    final ktl = weekly('ktl', 'Kinh tế lượng', 4, 765, 905, 'B1-305');
    final kntt = weekly('kntt', 'Kỹ năng thuyết trình', 4, 920, 1060, 'N2-105');
    // Thế giới K46 (tkb_01): thứ Hai Quản trị học 07:00 và Kinh tế lượng 13:00; XSTK thứ Năm 08:45; PTDL thứ Sáu 13:00.
    final qth = weekly('qth', 'Quản trị học', 1, 420, 720, 'A3-401');
    final ktl46 = weekly('ktl46', 'Kinh tế lượng', 1, 780, 1080, 'B1-305');
    final xstk = weekly('xstk', 'Xác suất thống kê', 4, 525, 720, 'A3-401');
    final ptdl = weekly('ptdl', 'Phân tích dữ liệu', 5, 780, 975, 'C1-201');
    final mkt = weekly('mkt', 'Marketing căn bản', 3, 420, 720, 'C2-204');
    final k46Periods = PeriodTable([
      [420, 510], [525, 615], [630, 720], [780, 870], [885, 975], [990, 1080], [1095, 1185], [1200, 1290],
    ]);

    List<Occurrence> around(List<CalEvent> es, DateTime d) =>
        expandOccurrences(es, const [], d.subtract(const Duration(days: 7)), d.add(const Duration(days: 8)));

    test('D1-01 change_16: một tin ba hành động, viết tắt KTL, bỏ tin nhắc lại và câu hỏi', () {
      const text = '''08:12
Nhóm lớp KTL – HK1 2026
46 thành viên
Thứ Năm, 15/10/2026
QV
Thầy Lê Quang Vinh
Thông báo lớp KTL:
Buổi học thứ Năm hôm nay (15/10) chuyển sang
phòng B2-402.
Thứ Năm tuần sau (22/10) lớp nghỉ.
Học bù sáng Chủ nhật 25/10, tiết 1–3, phòng N2-201.
Các bạn cập nhật lịch giúp thầy. 08:05
BN
Bảo Ngọc
Dạ em cảm ơn thầy ạ 08:07
QK
Quốc Khánh (Lớp trưởng)
Mọi người nhớ CN 25/10 học bù nha, tiết 1–3 đó 08:08
TV
Thảo Vy
Tiết 1–3 là 7h10 đúng không bạn? 08:09
QK
Quốc Khánh (Lớp trưởng)
Ừ đúng rồi, 7h10 tới 9h30 nha 08:10
GB
Gia Bảo
Hôm nay B2-402 thay vì B1-305 hả mọi người? 08:11
TV
Thảo Vy
Ừ, phòng B2-402 nha 08:12
Nhập tin nhắn...''';
      final r = ChangeReconciler();
      final ns = r.parseNotices(text, DateTime(2026, 10, 15, 8, 12), VnDateTimeParser(periods: uehPeriods()));
      expect(ns.map((n) => n.action), [ChangeAction.move, ChangeAction.cancel, ChangeAction.extra]);
      final move = ns[0];
      expect(move.date, DateTime(2026, 10, 15));
      expect(move.newLocation, 'B2-402');
      final res = r.reconcile(move, around([ktl, kntt], move.date!));
      expect(res.accepted, isTrue);
      expect(res.match!.event.id, 'ktl');
      expect(contestedRooms(move, res.match), isEmpty, reason: 'B1-305 là phòng cũ, N2-201 thuộc tin học bù');
      final x = r.toException(move, res.match!, id: 'x');
      expect(x.newStart, DateTime(2026, 10, 15, 12, 45), reason: 'đổi phòng giữ nguyên giờ');
      expect(x.newLocation, 'B2-402');

      final cancel = r.reconcile(ns[1], around([ktl, kntt], ns[1].date!));
      expect(cancel.accepted, isTrue);
      expect(cancel.match!.start, DateTime(2026, 10, 22, 12, 45));

      final extra = ns[2];
      expect(extra.newStart, DateTime(2026, 10, 25, 7, 10));
      expect(extra.newEnd, DateTime(2026, 10, 25, 9, 30));
      expect(extra.newLocation, 'N2-201');
      final er = r.reconcile(extra, around([ktl, kntt], extra.date!));
      expect(er.accepted, isTrue);
      expect(er.match!.event.id, 'ktl');
    });

    test('D1-02 change_17: tin không nêu môn, thứ Hai có hai môn → hỏi người dùng (không đoán theo tên nhóm)', () {
      const text = '''20:17
Lớp Kinh tế lượng K46 – Nhóm học tập
32 thành viên
Thứ Tư, 21/10/2026
LT
Lớp trưởng
Thông báo từ lớp trưởng:
Cả lớp ơi, thứ Hai tuần sau (26/10) cô bận
nên lớp mình nghỉ nha.
Học bù thì cô sẽ báo sau.
Mọi người không cần lên trường nhé. 20:15
NH
Ngọc Hà
Nghỉ môn nào vậy bạn? 20:16
LT
Lớp trưởng
Cô chỉ nhắn là thứ Hai nghỉ thôi, mình sẽ hỏi lại cô.
20:17
TA
Tuấn Anh
Ok bạn 20:18
MT
Minh Thư
Vậy mình ở nhà thứ Hai nha 20:19
Nhập tin nhắn...''';
      final r = ChangeReconciler();
      final ns = r.parseNotices(text, DateTime(2026, 10, 21, 20, 17), VnDateTimeParser(periods: k46Periods));
      expect(ns.length, 1);
      expect(ns.single.action, ChangeAction.cancel);
      expect(ns.single.date, DateTime(2026, 10, 26));
      final res = r.reconcile(ns.single, around([qth, ktl46, xstk], DateTime(2026, 10, 26)));
      expect(res.accepted, isFalse);
      expect(r.rank(ns.single, around([qth, ktl46], DateTime(2026, 10, 26))).map((o) => o.event.id).toSet(),
          containsAll(['qth', 'ktl46']));
    });

    test('D2-06 change_18: hai nguồn nói hai phòng khác nhau → cảnh báo, không tự ghi đè', () {
      const text = '''18:48
Lớp Kinh tế lượng K46 – Nhóm học tập
32 thành viên
Thứ Sáu, 23/10/2026
LT
Lớp trưởng
Cô vừa nhắn: Marketing căn bản thứ Tư 28/10 đổi
sang phòng C2-206 nhé cả lớp. 18:40
MT
Minh Thư
Dạ ok 18:41
PT
Phương Thảo
Mình thấy trên cổng sinh viên ghi C2-208 mà bạn
18:44
LT
Lớp trưởng
Ủa vậy hả? Mình chép theo tin cô nhắn riêng. 18:45
TT
Thu Trang
Vậy rốt cuộc phòng nào vậy mọi người? 18:46
LT
Lớp trưởng
Để mình hỏi lại cô rồi báo mọi người sau nha. 18:47
TA
Tuấn Anh
Ok bạn, chờ tin nha 18:48
Nhập tin nhắn...''';
      final r = ChangeReconciler();
      final ns = r.parseNotices(text, DateTime(2026, 10, 23, 18, 48), VnDateTimeParser(periods: k46Periods));
      expect(ns.length, 1);
      expect(ns.single.newLocation, 'C2-206');
      expect(ns.single.date, DateTime(2026, 10, 28));
      final res = r.reconcile(ns.single, around([mkt, qth], DateTime(2026, 10, 28)));
      expect(res.match!.event.id, 'mkt');
      expect(contestedRooms(ns.single, res.match), ['C2-208']);
    });

    test('D1-03 change_19: "mai" và "mốt" neo theo lúc chụp; mốt đã đúng giờ thì không tạo ngoại lệ trùng', () {
      const text = '''21:06
Lớp Kinh tế lượng K46 – Nhóm học tập
32 thành viên
LT
Lớp trưởng
Nhắc cả lớp:
• Mai (thứ Năm) môn Xác suất thống kê chuyển
sang học chiều, tiết 4–5, vẫn phòng A3-401.
• Mốt (thứ Sáu) Phân tích dữ liệu học 7h sáng như
cô báo hôm trước, phòng C1-201.
21:06
HM
Hà My
Mai học chiều tiết 4–5 đúng không bạn? 21:08
LT
Lớp trưởng
Đúng rồi nha 21:08
PL
Phương Linh
Mốt vẫn C1-201 ha 21:10
LT
Lớp trưởng
Ừ C1-201 nha 21:10
Nhập tin nhắn...''';
      final r = ChangeReconciler();
      final anchor = DateTime(2026, 10, 21, 21, 6);
      final ns = r.parseNotices(text, anchor, VnDateTimeParser(periods: k46Periods));
      expect(ns.length, 2);
      final mai = ns[0];
      expect(mai.date, DateTime(2026, 10, 22));
      final m = r.reconcile(mai, around([xstk, ptdl], mai.date!));
      expect(m.accepted, isTrue);
      final x = r.toException(mai, m.match!, id: 'x');
      expect(x.newStart, DateTime(2026, 10, 22, 13));
      expect(x.newEnd, DateTime(2026, 10, 22, 16, 15));

      final mot = ns[1];
      expect(mot.date, DateTime(2026, 10, 23));
      final p = r.reconcile(mot, around([xstk, ptdl], mot.date!));
      expect(p.match!.event.id, 'ptdl');
      final y = r.toException(mot, p.match!, id: 'y');
      expect(y.newStart, DateTime(2026, 10, 23, 7));
      expect(y.newEnd, DateTime(2026, 10, 23, 10, 15));
      // change_02 đã dời buổi này sang 07:00: tin nhắc lại không tạo ngoại lệ mới.
      final moved = expandOccurrences([ptdl], [
        EventException(
            id: 'c02',
            eventId: 'ptdl',
            originalDate: DateTime(2026, 10, 23),
            action: 'move',
            newStart: DateTime(2026, 10, 23, 7),
            newEnd: DateTime(2026, 10, 23, 10, 15),
            newLocation: 'C1-201'),
      ], DateTime(2026, 10, 23), DateTime(2026, 10, 24));
      expect(r.isNoop(mot, moved.single), isTrue);
    });
  });

  test('bảng tiết UEH mẫu dùng trong các test khác', () {
    expect(uehPeriods().startOf(1), 430);
  });
}
