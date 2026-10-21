# MyFlow – Chụp là xếp

**Chụp là xếp. Hẹn nhóm không lộ lịch. Lịch nhớ cả những buổi đã qua.**

App lịch cho người nhận lịch qua ảnh và tin nhắn. Chụp hoặc chia sẻ một ảnh có ngày giờ (thời khoá biểu, bảng ca, vé, tin giao hàng, thiệp mời) là thành sự kiện sau bước duyệt nhanh. Tin đổi lịch sửa đúng buổi cũ. Khi hẹn bạn bè, máy từng người tự trả lời "được/không" nên không ai lộ lịch. Lớp Lịch nhớ (nhắc rủ hội, hai streak, khoảnh khắc, tường ảnh tháng, đếm ngược) giữ lại cả những buổi đã qua.

- Không server, không API key, không tài khoản. Dữ liệu nằm trong một file SQLite trên máy.
- Lõi thuật toán (Dart thuần, có test) nằm ở `lib/domain/`.
- Tài liệu sản phẩm: bản định hướng lại vòng 9. Prototype: [`docs/prototype/myflow-prototype.html`](docs/prototype/myflow-prototype.html).

## Cần cài

- Flutter bản stable mới nhất (Dart ≥ 3.5; code dùng `Color.withValues` nên cần Flutter ≥ 3.27), Android Studio, emulator Android API 34 trở lên.
- VSCode với extension Flutter và Dart.

## Khởi tạo lần đầu (TV1, chỉ làm một lần)

```bash
unzip myflow.zip && cd myflow
flutter create . --project-name myflow --org vn.myflow --platforms=android
```

Sau đó:

1. Mở `android/app/src/main/AndroidManifest.xml`, chép các phần ghi chú "MyFlow" từ `docs/android/AndroidManifest.xml`: 4 quyền, `android:launchMode="singleTask"`, 3 intent-filter SEND.
2. Mở `android/app/build.gradle.kts`, đổi `minSdk = flutter.minSdkVersion` thành `minSdk = 24`.
3. Chạy:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

4. Đẩy lên GitHub:

```bash
git init && git add . && git commit -m "chore: khởi tạo MyFlow"
git branch -M main
git remote add origin https://github.com/<tai-khoan>/myflow.git
git push -u origin main
```

5. Trên GitHub: Settings → Branches → bảo vệ `main` (bắt buộc Pull Request, 1 người duyệt, CI xanh). Mời thành viên; sửa `.github/CODEOWNERS` thành username thật.

## Thành viên: lấy code và làm phần của mình

```bash
git clone https://github.com/<tai-khoan>/myflow.git
cd myflow
flutter pub get
git checkout -b feat/tv2-classifier
# code → flutter analyze && flutter test → commit
git fetch origin && git rebase origin/main
git push -u origin feat/tv2-classifier
```

Rồi mở Pull Request vào `main` trên GitHub. Có xung đột khi rebase: sửa file, `git add <file>`, `git rebase --continue`. Không chắc thì hỏi trong nhóm trước khi `--force`.

## Cấu trúc

```text
lib/
  core/       theme (màu ngữ nghĩa), tiện ích thời gian, tạo id
  domain/     thuật toán Dart thuần: đọc ngày giờ tiếng Việt, phân loại ảnh, đọc lưới, bảng ca,
              đối chiếu đổi lịch, báo trùng, mã lịch, Hỏi giờ, tuần nhẹ hay nặng, streak,
              nhắc rủ, âm lịch, bộ đo OCR trên ảnh mẫu
  data/       SQLite (sqflite), Repo, dữ liệu mẫu
  services/   OCR (ML Kit), nhận chia sẻ, gửi sang Zalo (share_plus), chọn ảnh, lịch điện thoại,
              nhắc nhở, widget
  state/      provider Riverpod, giờ bận của mình
  features/   shell (3 tab + nút Chụp), onboarding, today, calendar, capture, review, change,
              groups, memory (Lịch nhớ), settings, widgets dùng chung (có mascot Ghim)
test/         test cho domain, test trên chữ thật của bộ ảnh mẫu, test dựng từng màn
docs/         phân công, manifest mẫu, bộ ảnh mẫu có nhãn (dataset), prototype HTML
```

Ánh xạ với tài liệu (mục 4):

| Phần | Chức năng | Code chính |
|---|---|---|
| Vào lịch | V1 ảnh lưới, V2 ảnh đời sống, V3 gõ nhanh, V4 hộp duyệt, V5 lịch điện thoại | `capture`, `review`, `doc_classifier`, `timetable_parser`, `shift_parser`, `quick_parser`, `phonecal` |
| Đổi thì sửa | D1 sửa đúng buổi, D2 báo trùng, D3 nhắc | `change`, `change_reconciler`, `conflict_detector`, `reminder_planner` |
| Hẹn nhóm | H1 Hỏi giờ, H2 mức chia sẻ, H3 bản đồ giờ rảnh, H4 chốt, H5 Hỏi nhanh, H6 tự kiểm, H7 nhắn nhanh | `groups`, `ask_protocol`, `availability_codec`, `quick_message.dart` |
| Lịch nhớ | N1 nhắc rủ, N2 streak, N3 khoảnh khắc + tường ảnh, N4 đếm ngược + widget, N5 tuần nhẹ/nặng, N6 thẻ tuần, N7 âm lịch | `memory`, `nudges`, `streaks`, `week_load`, `week_card_screen.dart`, `lunar_calendar` |

Ngoài phạm vi (đã bỏ khỏi code): to-do và kế hoạch theo hạn, dự án nhóm, hồ sơ người dùng, khoá PIN, thời gian di chuyển giữa cơ sở, hỏi cả lớp, chat trong app.

## Các loại mã MyFlow

| Tiền tố | Nội dung | Ai tạo |
|---|---|---|
| `MFA1.` | Lời hỏi: tối đa 5 khung giờ, tối đa 3 lựa chọn kèo, có hạn dùng | Trưởng nhóm |
| `MFR1.` | Câu trả lời: chỉ vài bit được/không và tên | Thành viên |
| `MFW1.` | Mã lịch một tuần: 210 ô bận/rảnh, có thể làm mờ | Thành viên chọn chia sẻ |

Mã có thể nằm giữa một tin nhắn Zalo; app tự tìm tiền tố.

## Demo trên emulator

- Dữ liệu mẫu trung tính: một thời khoá biểu, lịch hẹn nha khoa trùng buổi thi, tin giao hàng, vé xem phim, ba nhóm (Nhóm Marketing, Hội bạn cấp 3, Gia đình), lịch sử buổi hẹn và khoảnh khắc để streak, nhắc rủ, tường ảnh có dữ liệu. Cài đặt → Dữ liệu trên máy → Nạp lại dữ liệu mẫu khi cần.
- Chia sẻ chữ vào app (giả lập tin Zalo đổi lịch):

```bash
adb shell am start -a android.intent.action.SEND -t text/plain \
  --es android.intent.extra.TEXT "Lớp Quản trị học thứ 2 tuần sau nghỉ học nhé"
```

- Ảnh: kéo thả ảnh vào cửa sổ emulator, rồi chia sẻ từ app Ảnh hoặc bấm nút Chụp ở giữa thanh dưới.
- Hỏi giờ không cần máy thứ hai: Nhóm → Nhóm Marketing → Hỏi giờ → tạo mã → mở lời hỏi ở mục "Lời hỏi đã gửi" → "Thành viên mẫu trả lời".
- Emulator khó quét QR của nhau: dùng điện thoại thật quét mã trên màn laptop, hoặc dán mã dạng chữ.

## Kiểm tra OCR bằng bộ ảnh mẫu (gate G1)

Ảnh và nhãn nằm ở `docs/dataset/` (`labels.csv`: file, loại, môn/tiêu đề, thứ, tiết/giờ, phòng, hạn, dev/test, ghi chú) và được đóng gói kèm bản thử (khoảng 10 MB, khai báo trong `pubspec.yaml`; bỏ khi build bản phát hành).

- Trên máy: Cài đặt → Dữ liệu trên máy → **Kiểm tra OCR bằng bộ ảnh mẫu**. App đọc từng ảnh bằng ML Kit, đoán loại, rồi so tên môn, phòng, giờ, hạn với nhãn: đúng dấu, chỉ đúng khi bỏ dấu, hoặc không thấy. Lọc được ảnh dev (2/3) và ảnh giữ riêng (1/3). Nút "Thử camera" chụp một ảnh và hiện chữ đọc được, không lưu gì.
- Không cần máy: `test/dataset_fixtures_test.dart` chạy bộ phân loại và bộ đọc ngày giờ trên chữ chép lại từ ảnh mẫu (thời khoá biểu, lịch thi bảng và tin nhắn, nghỉ + học bù, dời ngày, danh sách bài tập LMS).

## Package

| Package | Dùng cho | Phiên bản |
|---|---|---|
| flutter_riverpod | State | ^3.0.0 |
| sqflite, path | SQLite | ^2.4.0, ^1.9.0 |
| google_mlkit_text_recognition | OCR trên máy | ^0.15.0 |
| receive_sharing_intent | Nhận chia sẻ | ^1.9.0 |
| image_picker | Chọn ảnh | ^1.2.0 |
| flutter_card_swiper | Vuốt duyệt | ^7.0.0 |
| mobile_scanner, qr_flutter | Quét và tạo QR | ^7.0.0, ^4.1.0 |
| device_calendar, timezone | Đọc/ghi lịch điện thoại | ^4.3.1, ^0.9.0 (device_calendar yêu cầu timezone ^0.9) |

| share_plus | Gửi tin mời, nhắn nhanh, thẻ tuần sang Zalo | ^13.3.1 |
| path_provider | Lưu ảnh khoảnh khắc, tạo ảnh thẻ tuần | ^2.1.6 |
| flutter_local_notifications, home_widget, table_calendar | Nhắc, widget, lịch | xem pubspec.yaml |

Thêm package mới trong PR riêng, báo nhóm trước.
