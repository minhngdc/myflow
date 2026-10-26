# MyFlow – Chụp là xếp

**Chụp là xếp. Hẹn nhóm không lộ lịch.** (đặc tả V15: Hôm nay · Lịch · Việc · Nhóm, mascot N8)

Lịch cá nhân cho mọi người có lịch qua ảnh, tin nhắn hoặc giọng nói. Dùng được như một app lịch tối giản: tạo/sửa/xoá sự kiện và việc cần làm, lặp ngày/tuần/tháng/năm (sửa, xoá theo phạm vi một lần / từ lần này / cả chuỗi, có Hoàn tác), chạm giờ trống trên lưới để tạo nhanh, tìm kiếm. Ảnh có ngày giờ (thời khoá biểu, bảng ca, vé, tin giao hàng) thành sự kiện sau bước duyệt; tin đổi lịch sửa đúng buổi cũ. Việc nằm ở tab riêng, chỉ cần tên (hạn tuỳ chọn); đếm ngược cho dịp đặc biệt; hình nền phủ toàn app; khung cảnh tuần N8 với nhân vật bạn chọn. Khi hẹn nhóm, máy từng người tự trả lời "được/không" nên không ai lộ lịch.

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
              đối chiếu đổi lịch, báo trùng và khoảng đệm, lặp (occurrence.dart), việc cần làm
              (tasks.dart), mã lịch, Hỏi giờ, nhắc, âm lịch, bộ đo OCR trên ảnh mẫu
  data/       SQLite (sqflite), Repo, dữ liệu mẫu
  services/   OCR (ML Kit), nhận chia sẻ, gửi sang Zalo (share_plus), chọn ảnh, lịch điện thoại,
              nhắc nhở, widget
  state/      provider Riverpod, giờ bận của mình
  core/kit.dart  đường dẫn bộ hình V15 (mascot N8, cảnh Nền nhà, avatar, icon minh hoạ, sticker)
  features/   shell (4 tab + nút + Tạo), onboarding, today (lời chào, khung cảnh N8), calendar (lưới giờ,
              tạo nhanh, biểu mẫu, tìm kiếm), tasks (tab Việc), pocket (Túi sự kiện, đếm ngược),
              capture, review, change, groups, settings (Giao diện toàn app, Bạn đồng hành và Nền nhà),
              widgets dùng chung (wallpaper.dart: hình nền toàn app; scene_view.dart: khung N8;
              mascot.dart: nhân vật, sticker, avatar, icon)
test/         test cho domain, test trên chữ thật của bộ ảnh mẫu, test dựng từng màn
docs/         phân công, manifest mẫu, bộ ảnh mẫu có nhãn (dataset), prototype HTML
```

Ánh xạ với đặc tả V15:

| Phần | Chức năng | Code chính |
|---|---|---|
| C0 baseline | CRUD sự kiện và việc, lặp + ngoại lệ, sửa/xoá theo phạm vi + Hoàn tác, nhắc, tìm kiếm | `calendar/event_actions.dart`, `event_editor_screen.dart`, `tasks/`, `search_screen.dart`, `domain/tasks.dart`, `occurrence.dart` |
| Tạo như Google Calendar | Chạm giờ trống (tròn 30 phút, mặc định 60 phút), nhấn giữ rồi kéo chọn khoảng, nút + Tạo (Sự kiện / Việc; Nói, Ảnh là cách nhập), "Thêm tùy chọn" sang biểu mẫu đầy đủ | `calendar/quick_create.dart`, `calendar_screen.dart` |
| Việc (tab riêng) | Chỉ cần tên; hạn, lặp, nhắc tuỳ chọn; lọc Đang làm / Hôm nay / Sắp tới / Quá hạn / Chưa có hạn / Đã xong; gõ nhanh "nộp báo cáo thứ 6 14h" tự hiểu hạn; "Xếp thời gian làm" giữ giờ trên Lịch; mốc hạn trên Lịch bật/tắt được (không chiếm giờ bận) | `tasks/tasks_screen.dart`, `task_editor_screen.dart`, `domain/tasks.dart` |
| Mascot N8 | 4 nhân vật × 11 tư thế PNG ghép riêng với cảnh Nền nhà (8 cảnh) và cảnh theo dịp (quán, biển, núi, phố); trạng thái tính từ lịch/việc, sheet "Vì sao?", phản hồi chỉnh ngưỡng, xem thử có nhãn; sticker trạng thái ở trạng thái trống, đang đọc ảnh, xong việc | `today/scene_card.dart`, `widgets/scene_view.dart`, `widgets/mascot.dart`, `domain/scene_state.dart` |
| Countdown | Cờ "Đếm ngược · dịp đặc biệt"; tối đa 2 ở Hôm nay, lớn ở Chi tiết, đầy đủ ở Túi sự kiện; đã qua là "Đã qua" | `pocket/pocket_screen.dart`, `AppData.countdowns` |
| Giao diện toàn app | Sáng/tối/theo máy; hình nền phủ mọi màn (appbar, tab, màn con, cài đặt): 5 dải màu + 13 ảnh `assets/themes` + ảnh của bạn, 3 mức độ rõ; thẻ nội dung giữ nền đặc; bảng màu bề mặt. Tách hẳn khỏi Nền nhà của mascot | `settings/appearance_screen.dart`, `widgets/wallpaper.dart`, `settings/companion_screen.dart` |
| Nhập thông minh | V1 ảnh lưới, V2 ảnh đời sống, V3 gõ, V4 hộp duyệt, V5 lịch điện thoại, V6 nói | `capture`, `review`, `doc_classifier`, `timetable_parser`, `shift_parser`, `quick_parser`, `phonecal` |
| Đổi thì sửa | D1 sửa đúng buổi, D2 báo trùng + khoảng đệm, D3 nhắc | `change`, `change_reconciler`, `conflict_detector`, `reminder_planner` |
| Hẹn nhóm | H1 Hỏi giờ, H2 mức chia sẻ, H3 bản đồ giờ rảnh (người chưa chia sẻ không tính là rảnh), H4 chốt | `groups`, `ask_protocol`, `availability_codec` |

Đã bỏ theo V15: Timeline việc (A18), Hỏi nhanh (H5), nhắn nhanh mẫu (H7), mã xin dời (giữ cảnh báo trùng), nhờ thay ca, streak mở app, nhắc rủ hội, tường ảnh tháng có nhân vật, Ghim (chỉ còn một nhân vật), thẻ tuần, màn môn học riêng. Không làm: chat trong app, Kanban/Pomodoro/giao việc, thanh toán, Cloud Storage.

Bộ hình: `assets/visual_assets_complete/assets` (mascot, cảnh, avatar, icon, sticker) và `assets/themes` (hình nền toàn app, nén từ `assets/background`; thư mục `assets/background` không đóng gói vào app). Icon thao tác vẫn là Lucide để giữ tương phản và chế độ tối; icon PNG chỉ ở chỗ minh hoạ.

Chưa làm (cần bước tiếp theo): đồng bộ Nhóm qua Firebase Spark (QR mời nhóm, duyệt thành viên, bitmap bận/rảnh theo đồng ý, Security Rules) — cần project Firebase và `flutterfire configure` trên tài khoản của nhóm; kéo khối sự kiện đã lưu trên lưới giờ (P1 nâng cấp).

## Tài khoản và máy chủ

Đăng nhập/đăng ký gọi máy chủ FastAPI (`/auth/register`, `/auth/login`, `/users/me`); có lối "Dùng ngay, không cần tài khoản". Token lưu bằng `flutter_secure_storage`, hết hạn sau 60 phút (máy chủ chưa có refresh token) thì app báo đăng nhập lại; lịch trên máy vẫn dùng bình thường.

- Địa chỉ mặc định: `https://myflow-backend-kpei.onrender.com`. Chạy máy chủ local: `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000`.
- Máy chủ miễn phí ngủ khi rảnh: lần gọi đầu có thể mất 30–60 giây, giao diện báo "đang đánh thức máy chủ".
- Đồng bộ lịch và việc (`/tasks`, `/events`) tắt mặc định, bật trong Cài đặt → Tài khoản. So khớp ba chiều theo dấu vân tay; không gửi lịch riêng tư, ảnh nguồn, chữ OCR, giọng nói, lịch âm; việc chưa có hạn ở lại trên máy vì `due_at` bắt buộc; chặn xoá hàng loạt.
- Nhóm online (`/groups`): tạo nhóm có mã mời, tham gia bằng mã hoặc QR `MFG.<mã>`, xem thành viên, rời/xoá nhóm. Giờ rảnh vẫn trao đổi bằng mã MyFlow.
- Code: `lib/services/api/` (client, auth, sync, groups), `lib/state/account.dart`, `features/auth/`, `settings/account_screen.dart`, `groups/online_groups_screen.dart`; test với máy chủ giả: `test/api_sync_test.dart`.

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
