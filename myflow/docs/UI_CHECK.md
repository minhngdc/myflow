# Checklist giao diện

Tinh thần "sổ tay tự viết" trên Material 3: nền trung tính, nội dung là thẻ, màu chỉ để mang nghĩa.
Token màu ở `lib/core/theme.dart` (`Brand`, `FlowPalette` sáng và tối), thành phần dùng chung ở `lib/features/widgets/ui.dart`, mascot ở `lib/features/widgets/mascot.dart`.

## Quy ước

- Màu ngữ nghĩa, mỗi màu một nghĩa và luôn đi kèm chữ hoặc biểu tượng: họ xanh dương là sự kiện (xanh buổi học, xanh ngọc ca làm, xanh chàm sự kiện đời sống), cam là thi và hạn nộp, xanh lá là nhóm và câu trả lời "được", tím là gợi ý của app, đỏ là xung đột.
- Font nhúng sẵn (OFL): Manrope cho tiêu đề, nút; Nunito Sans cho nội dung. Cả hai đủ dấu tiếng Việt.
- Câu chữ: tiếng Việt đời thường ("Mai có hạn nộp báo cáo", không "Deadline: 1 task"), không lộ mã nội bộ (V1, H5…) hay công thức trên giao diện.
- Vùng chạm tối thiểu 44–48 dp. Tôn trọng cài đặt giảm chuyển động (Ghim chỉ lắc khi đang đọc ảnh).
- Empty state luôn có một hành động; lỗi một ảnh không chặn các ảnh khác.

## Mascot Ghim

Tờ giấy note vàng, góc gập, ghim đỏ; năm biểu cảm vẽ bằng `CustomPainter`, đọc rõ ở cỡ 40 px và chế độ tối. Tắt được trong Cài đặt → Lịch nhớ (khi tắt chỉ còn chữ).

| Trạng thái | Biểu cảm | Câu mẫu | Ở đâu |
|---|---|---|---|
| Hôm nay trống, Hộp duyệt về 0 | Thong thả, vui | "Hôm nay thong thả nha." | Hôm nay, Hộp duyệt |
| Đang đọc ảnh | Nheo mắt đọc | "Để mình đọc xíu…" | Bảng Đang đọc |
| Tuần nặng | Lo nhẹ | "Thứ 5 hơi chật, chỉ còn 2 giờ trống." | Hôm nay |
| Chuỗi nghỉ hoặc đứt | Động viên | "Chuỗi nghỉ một nhịp, kỷ lục 5 tuần vẫn còn đó." | Hôm nay, bảng Streak |
| Nhắc rủ hội | Nháy mắt | "Lâu rồi hội mình chưa gặp. Hỏi giờ không?" | Hôm nay, Nhóm |

Không đặt Ghim ở màn quyền riêng tư, mã chia sẻ, xoá dữ liệu. Thẻ lịch tuần có Ghim nhỏ ở góc, tắt được.

## Luồng vào app

Splash gốc Android → Splash có hoạt ảnh → Onboarding 2 trang (lần đầu) → Khung chính: 3 tab Hôm nay · Lịch · Nhóm, nút Chụp ở giữa thanh dưới, Hộp duyệt có số đếm ở góc phải thanh dưới, cài đặt ở ảnh đại diện.

## Từng màn

| Màn | Sáng | Tối | Trống | Lỗi / đang tải |
|---|---|---|---|---|
| Onboarding 2 trang | ☐ | ☐ | — | ☐ từ chối quyền Lịch |
| Hôm nay (xung đột, kế tiếp, từ ảnh, đếm ngược, nhắc rủ, khoảnh khắc, tuần nhẹ/nặng, streak) | ☐ | ☐ | ☐ "Hôm nay thong thả nha" | ☐ |
| Bảng Đang đọc | ☐ | ☐ | ☐ không đọc ra mục nào | ☐ ảnh lỗi |
| Hộp duyệt | ☐ | ☐ | ☐ "Đã xếp xong" | ☐ |
| Ảnh gốc, bảng ca | ☐ | ☐ | — | ☐ OCR lỗi, chữ thô |
| Đối chiếu thay đổi | ☐ | ☐ | ☐ không khớp buổi nào | ☐ |
| Lịch: tuần, ngày, tháng (tường ảnh) | ☐ | ☐ | ☐ "Ngày trống" | ☐ |
| Chi tiết sự kiện (đếm ngược, âm lịch, khoảnh khắc, nhắn nhanh) | ☐ | ☐ | — | ☐ |
| Nhóm, chi tiết nhóm | ☐ | ☐ | ☐ chưa có nhóm | ☐ |
| Hỏi giờ, trả lời, kết quả, Hỏi nhanh | ☐ | ☐ | ☐ chưa ai trả lời | ☐ mã hết hạn |
| Giờ rảnh và mức chia sẻ | ☐ | ☐ | ☐ mức chỉ trả lời thì ẩn bản đồ | ☐ mã đã thu hồi |
| Thẻ lịch tuần | ☐ | ☐ | — | ☐ không mở được bảng Chia sẻ |
| Cài đặt, Lịch nhớ, Kiểm tra OCR | ☐ | ☐ | — | ☐ |

`test/screens_smoke_test.dart` mở mọi màn với dữ liệu mẫu và font thật để bắt lỗi dựng giao diện; vẫn cần xem bằng mắt trên điện thoại.
