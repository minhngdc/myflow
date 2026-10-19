# Checklist giao diện (T27)

Giao diện bám theo `docs/prototype/myflow-prototype.html`. Token màu nằm ở `lib/core/theme.dart` (`FlowPalette`, sáng và tối), thành phần dùng chung ở `lib/features/widgets/ui.dart`.

## Quy ước

- Font Be Vietnam Pro nhúng trong `assets/fonts` (OFL), không tải lúc chạy, nên app vẫn chạy offline.
- Mỗi màu một nghĩa: xanh dương buổi học, xanh ngọc ca làm, cam thi và hạn, xanh lá nhóm và "được", tím gợi ý, đỏ xung đột. Dùng `Tone` thay cho mã màu viết tay.
- Màu luôn đi kèm chữ hoặc biểu tượng (ví dụ chip "Quá hạn", "Trùng", "Đổi phòng").
- Vùng chạm tối thiểu 40–48 dp (`PillButton`, `ToneButton`, `ListRow`).
- Thành phần: `FlowCard` (thẻ, có `tone`), `Eyebrow`, `SectionHeader`, `ToneChip`, `PillButton`, `LeadIcon`, `ListGroup` + `ListRow`, `FlowSegmented`, `NoteBox`, `EmptyState`, `ChangePair`, `Countdown`, `CodeBox`, `DotRow`.

## Từng màn

| Màn | Sáng | Tối | Trống | Lỗi / đang tải |
|---|---|---|---|---|
| Hôm nay | ☐ | ☐ | ☐ theo hồ sơ | ☐ |
| Lịch tuần / ngày | ☐ | ☐ | ☐ "Ngày trống" | ☐ |
| Hộp duyệt | ☐ | ☐ | ☐ "Đã xếp xong" | ☐ |
| Ảnh gốc & bảng ca | ☐ | ☐ | ☐ | ☐ |
| Đối chiếu thay đổi | ☐ | ☐ | ☐ không thấy thay đổi | ☐ |
| Việc / Bây giờ làm gì / Kế hoạch | ☐ | ☐ | ☐ | ☐ |
| Nhóm / Hỏi giờ / Trả lời / Kết quả | ☐ | ☐ | ☐ chưa có nhóm | ☐ mã hết hạn |
| Giờ rảnh / Hỏi nhanh / Nhờ đổi ca | ☐ | ☐ | ☐ | ☐ |
| Dự án nhóm | ☐ | ☐ | ☐ | ☐ |
| Lịch điện thoại | ☐ | ☐ | ☐ | ☐ từ chối quyền |
| Cài đặt / Quyền riêng tư / Widget | ☐ | ☐ | — | ☐ |
| Onboarding 3 trang | ☐ | ☐ | — | — |

`test/screens_smoke_test.dart` mở mọi màn với dữ liệu mẫu để bắt lỗi dựng giao diện; vẫn cần xem bằng mắt trên điện thoại.
