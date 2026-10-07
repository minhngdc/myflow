# MyFlow – Chụp là xếp

Trợ lý lịch và hẹn nhóm cho người nhận lịch qua ảnh và tin nhắn. Chia sẻ ảnh thời khoá biểu, bảng ca, thông báo đổi lịch vào app; app đọc chữ ngay trên máy, bạn vuốt để duyệt, lịch tự xếp. Khi hẹn nhóm, mỗi máy tự trả lời "được/không" nên không ai phải gửi lịch cho ai.

- Không server, không API key. Dữ liệu nằm trong SQLite trên máy.
- Lõi thuật toán (Dart thuần, có test) nằm ở `lib/domain/`.
- Phân công chi tiết: [`docs/PHAN_CONG.md`](docs/PHAN_CONG.md).

> **Lưu ý:** code này được viết và kiểm cú pháp, kiểm `import`, nhưng **chưa được build bằng Flutter SDK** ở nơi tạo ra nó. Ngày 1, TV1 chạy `flutter analyze` và sửa các lỗi nhỏ nếu có (task T01).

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
  core/       theme, tiện ích thời gian, tạo id
  domain/     thuật toán Dart thuần (đọc ngày giờ, phân loại ảnh, đọc lưới TKB,
              đối chiếu đổi lịch, lập kế hoạch EDF, báo trùng, mã lịch, Hỏi giờ)
  data/       SQLite (sqflite), Repo, dữ liệu mẫu
  services/   OCR (ML Kit), nhận chia sẻ, chọn ảnh, lịch điện thoại, nhắc nhở
  state/      provider Riverpod, giờ bận của mình
  features/   các màn: shell, onboarding, today, calendar, review, tasks,
              now, plan, groups, settings, widgets dùng chung
test/         test cho lib/domain
docs/         phân công, manifest mẫu, mẫu nhãn ảnh
```

Ánh xạ với hồ sơ: trụ A (Chụp là vào lịch) → `capture`, `review`, `doc_classifier`, `vn_datetime_parser`, `timetable_parser`; trụ B → `change_reconciler`, `conflict_detector`; trụ C → `groups`, `availability_codec`, `ask_protocol`; trụ E → `planner`, `now`, `plan`; trụ F → `today`, `settings`.

## Các loại mã MyFlow

| Tiền tố | Nội dung | Ai tạo |
|---|---|---|
| `MFA1.` | Lời hỏi: tối đa 5 khung giờ, tối đa 3 lựa chọn kèo, có hạn dùng | Trưởng nhóm |
| `MFR1.` | Câu trả lời: chỉ vài bit được/không và tên | Thành viên |
| `MFW1.` | Mã lịch một tuần: 210 ô bận/rảnh, có thể làm mờ | Thành viên chọn chia sẻ |

Mã có thể nằm giữa một tin nhắn Zalo; app tự tìm tiền tố.

## Demo trên emulator

- Dữ liệu mẫu có sẵn: 5 môn học, 1 ca làm, 1 lịch thi, 4 việc, "Nhóm Marketing" với 3 thành viên mẫu có mã lịch. Cài đặt → Nạp lại dữ liệu mẫu khi cần.
- Chia sẻ chữ vào app (giả lập tin Zalo đổi lịch):

```bash
adb shell am start -a android.intent.action.SEND -t text/plain \
  --es android.intent.extra.TEXT "Lớp Kinh tế lượng thứ 2 tuần sau nghỉ học nhé"
```

- Ảnh: kéo thả ảnh vào cửa sổ emulator, rồi chia sẻ từ app Ảnh hoặc dùng nút Thêm ảnh.
- Hỏi giờ không cần máy thứ hai: Nhóm → Nhóm Marketing → Hỏi giờ → tạo mã → mở lời hỏi trong mục Lời hỏi → "Thành viên mẫu trả lời".
- Emulator khó quét QR của nhau: dùng điện thoại thật quét mã trên màn laptop, hoặc nút "Dán mã".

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

Thêm package mới (table_calendar, flutter_local_notifications, fl_chart, home_widget, google_fonts) trong PR riêng, báo nhóm trước.
