# Checklist giao diện

Bố cục học từ TickTick (danh sách gom nhóm, mục thu gọn, ô tick tròn, nút "+" tròn), màu và chữ theo bộ nhận diện MyFlow.
Token màu ở `lib/core/theme.dart` (`Brand`, `FlowPalette` sáng và tối), thành phần dùng chung ở `lib/features/widgets/ui.dart`.

## Quy ước

- Màu thương hiệu: nền Ice Blue `#F5F8FF` (khoảng 60%), xanh chính `#3298FF` (25%), xám trung tính (10%), vàng `#FFD95A` để nhấn (5%). Chữ `#243247`, chữ phụ `#8B98AA`.
- Chữ trên nền vàng, xanh ngọc, mint dùng xanh đậm (`FlowPalette.onBase`) để dễ đọc.
- Font nhúng sẵn (OFL): Manrope cho tiêu đề, nút; Nunito Sans cho nội dung. Cả hai đủ dấu tiếng Việt.
- Mỗi màu một nghĩa: xanh dương buổi học, xanh ngọc ca làm, vàng cam thi và hạn, mint nhóm và "được", tím gợi ý, đỏ xung đột. Màu luôn đi kèm chữ hoặc biểu tượng.
- Câu chữ: tiếng Việt đời thường, không lộ mã nội bộ (A1, C8…), không công thức (U, k, EDF) trên giao diện.
- Vùng chạm tối thiểu 40–48 dp.
- Thành phần chính: `FlowCard`, `HeroCard`, `PageTitle`, `SectionHeader`, `CollapsibleSection`, `ListGroup` + `ListRow`, `TaskCheck`, `TaskTile`, `OccurrenceTile`, `ToneChip`, `PillButton`, `FlowSegmented`, `EmptyState`, `NoteBox`, `AvatarStack`, `SuggestionTile`.

## Luồng vào app

Splash gốc Android (nền Ice Blue + logo) → Splash có hoạt ảnh → Tạo hồ sơ (lần đầu) → Khoá PIN (nếu bật) → Onboarding 3 bước → Khung chính.

## Từng màn

| Màn | Sáng | Tối | Trống | Lỗi / đang tải |
|---|---|---|---|---|
| Splash, Tạo hồ sơ, Khoá PIN | ☐ | ☐ | — | ☐ sai PIN |
| Hôm nay (dải tuần, Cần chú ý, Tiếp theo) | ☐ | ☐ | ☐ theo hồ sơ | ☐ |
| Lịch: tháng, tuần, 3 ngày, ngày, dải 0h–6h | ☐ | ☐ | ☐ "Ngày trống" | ☐ |
| Việc (mục thu gọn, vuốt xong/xoá) | ☐ | ☐ | ☐ | ☐ |
| Hộp duyệt | ☐ | ☐ | ☐ "Đã xếp xong!" | ☐ |
| Nhóm, chi tiết nhóm (giờ hẹn hợp nhất) | ☐ | ☐ | ☐ chưa có nhóm | ☐ |
| Hẹn nhóm, trả lời, kết quả | ☐ | ☐ | ☐ không có gợi ý | ☐ mã hết hạn |
| Bây giờ làm gì, kế hoạch tuần, ôn thi | ☐ | ☐ | ☐ | ☐ |
| Cài đặt và các trang con | ☐ | ☐ | — | ☐ |

`test/screens_smoke_test.dart` mở mọi màn với dữ liệu mẫu và font thật để bắt lỗi dựng giao diện; vẫn cần xem bằng mắt trên điện thoại.
