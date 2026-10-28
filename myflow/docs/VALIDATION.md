# Kết quả kiểm thử nâng cấp backend MyFlow V15

Ngày 28/10/2026 (Asia/Saigon). Chỉ môi trường thử nghiệm local; không deploy và không chạy migration production.

| Milestone | Kết quả thực tế |
|---|---|
| M0 audit | Đọc Flutter, ZIP và đủ 6 trang PDF; đối chiếu OpenAPI Render HTTP 200. Chưa có catalog/schema production hoặc dashboard Render. |
| M1 migrations/task | 3 migrations additive, baseline catalog + checksum + lock; apply hai lần trên fixture PostgreSQL không thay legacy row; task không hạn POST/PATCH và Flutter push/pull đã test. |
| M2 sessions | Login/refresh rotation/replay/logout/revoke session và ownership đã test PostgreSQL. Account/IP throttle đã test. Flutter secure storage/serialized refresh đã triển khai. |
| M3 invite | Expiry/revoke/static-code rejection, pending/approval, cross-group access, admin permission và last-use race đã test PostgreSQL. |
| M4 availability/hẹn | Consent default unknown, strict payload privacy, CAS/revoke race, expiry, member removal, suggestion/confirm/RSVP, offset UTC/IANA và recheck hẹn đã test PostgreSQL. |
| M5 regression | Backend 21/21 pass; Flutter 247/247 pass (vòng cuối 86s). Analyzer cuối ghi bên dưới; native standalone đạt 18/18 mốc. |
| M6 thiết bị | Người dùng đã cho phép dùng một điện thoại Samsung SM-A115F Android 12 + một emulator Android 12. Cả hai chạy APK QA riêng; vòng cuối đạt 18/18 mốc, không có failed, gồm SQLite, trực tiếp Keystore, task không hạn, nhóm/pending/approval/busy-free/hẹn/RSVP/recheck/revoke/remove/refresh/logout. Controller tự động qua REST + native plugins và mount màn Nhóm thật; chưa phải nghiệm thu mọi thao tác UI/phần cứng. |

## Lệnh và môi trường
- PostgreSQL 16-alpine Docker, chỉ publish 127.0.0.1:55439; database myflow_test_v15. Dữ liệu thử, không dùng .env ZIP.
- `python -m pytest backend/tests -q --tb=short`: 21 passed, 66.64s. Gồm 6 unit tests legacy cập nhật và 15 PostgreSQL HTTP integration tests. Một cảnh báo deprecation Starlette TestClient/httpx; không có test fail. Fixture chỉ mô phỏng schema lõi được dùng, không thay thế restore clone production.
- `flutter test`: vòng cuối 247 passed, 86s; log build/flutter-regression-final.log. Đã thêm kiểm tra account switch hỏi lại consent backup và hẹn online giữ EventKind.meeting/teamId cho N8, id ổn định và UTC. Bao gồm parser/dataset, Diff, recurrence, task, availability, N8, themes/screen smoke và test mới task không hạn/refresh/privacy. Một số plugin native không có trên desktop nên log MissingPluginException trong fallback; test vẫn pass. Không coi đó là bằng chứng OCR/micro/notification thật pass.
- Analyzer ban đầu phát hiện import/field thừa và style braces trong code vừa sửa; đã sửa. Vòng cuối flutter analyze: No issues found, 94.6s; log build/flutter-analyze-final.log. git diff --check cũng không có lỗi whitespace.
- Build thiết bị ban đầu dùng Gradle heap 8GB trên máy 8GB RAM gây thiếu tài nguyên; dừng build đó và giới hạn heap 2GB, metaspace 1GB, workers 2. Lỗi import Base64 trong guard QA đã sửa. Plugin device_calendar/home_widget hiện còn cảnh báo KGP và SDK XML tool version.

## An toàn và phần chưa nghiệm thu
- Không tạo Firebase, không đổi hosting/billing, không đăng nhập hoặc tạo dữ liệu test trên Render. Không chép .env/.git từ ZIP, không commit/push secrets.
- Chưa biết DB host/schema/default/constraints/triggers production, SSL và backup/restore Render. Migrations chưa được chạy trên clone production. Runner chủ động từ chối apply ngoài local test DB.
- API mới UTC aware/IANA; legacy naive vẫn giữ compatibility. Chưa chuyển hàng loạt cột/thời điểm cũ hoặc thêm row-version cho toàn bộ sync cá nhân: cần mapping timezone có bằng chứng và migration trên clone đã duyệt.
- Cần pilot bổ sung QR/camera thật, offline bật/tắt mạng thật, OCR ảnh, micro vi-VN, notification, DST/recurrence trên thiết bị, xác nhận dữ liệu hiện có sau nâng cấp và đồng bộ nhiều thiết bị kéo dài. Bài test nhóm tự động không thay thế toàn bộ QA native của V15.
- Bản QA dùng application id vn.myflow.myflow.qa, SQLite/Keystore riêng; package chính và dữ liệu đang dùng được giữ nguyên. QA-only server bootstrap/stage không được import trong main.py và không được deploy.

## Bằng chứng thiết bị và việc dọn QA
- `build/qa-native-result.json`: passed=true và đủ 18 tên mốc, không chứa credentials/invite; `build/qa-build-manifest.json` lưu SHA256 APK và entrypoint QA. APK cố định `build/myflow-v15-qa-final.apk` chỉ là artifact QA, không phải release từ toàn bộ source cuối (helper N8 bổ sung sau build, đã regression test riêng).
- `build/qa-screen-B.png`: màn PASS điện thoại. Không chụp màn A vòng cuối vì QA không foreground; không thu thập màn ứng dụng cá nhân. Mốc A vẫn hoàn tất trên emulator.
- Runner integration_test ban đầu không hoàn tất (build/USB/debugger/timeout); các lần standalone trước có một vòng luồng nhóm đạt và một vòng ApiException chưa xác định. Không gộp các lần dở thành pass. Vòng reset cuối độc lập đạt cả 18 mốc. Host 8GB RAM từng chỉ còn khoảng 600 MB, emulator có System UI ANR; cần pilot lặp lại trên thiết bị/tài nguyên ổn định.
- Đã shutdown QA server và xác nhận drop đúng schema test riêng, dừng USB bridge, gỡ riêng reverse port 18080, tắt emulator QA và dừng container myflow-v15-audit-pg. Không xóa database production, không cài đè package chính; app QA là vn.myflow.myflow.qa.
- Hướng dẫn chạy lại và checklist còn lại: ANDROID_TWO_DEVICE_QA.md, backend/README.md. Các artifact build/log được gitignore.

## Bổ sung nghiệm thu pilot ngày 28/10/2026
Kết quả baseline ở trên giữ để đối chiếu, không cộng gộp với bài mới thành chứng nhận release. Đợt tiếp tục: PostgreSQL 22 passed (58.99s, build/backend-pilot-rerun.log); Flutter full 262 passed (72s, build/pilot-flutter-final.log). Có regression SQLite v6→v7, PNG decode, OCR native fixtures, handoff Nhận/Undo và account-switch race. Native đã có một vòng 3/3 ML Kit/review gestures/bốn tab; thử nghiệm raw text reorder làm số trường giảm nên đã bỏ; metric raw vòng cuối không thu hồi được sau cleanup runner, không tự suy ra điểm mới. Release build/analyzer và startup được ghi riêng ở phần chốt; xem RELEASE_READINESS_V15.md. Không coi QR camera/micro/notification hoặc clone production là PASS.

### Chốt native source cuối

Samsung SM-A115F Android 12: flutter drive chạy 3/3 PASS sau khi người dùng mở khóa; log build/pilot-drive-final.log, APK test cố định build/pilot-native-tests.apk và build/pilot-native-final-summary.json. Vòng trước khi mở khóa timeout không được tính PASS. Driver cleanup sandbox QA làm raw JSON vòng cuối không còn; chỉ số OCR 223/315 đúng dấu và 250/315 bỏ dấu là baseline riêng, không phải metric mới. Native test gồm ML Kit 52 PNG, UI Review Nhận/Undo và bốn tab; chưa phải camera/gallery→Review toàn luồng hoặc UI nhóm hai máy.

### Kiểm tra release phát hiện lỗi mới

Full Flutter sau sửa UI lỗi OCR: 262/262 PASS, 72s. Ảnh change_16 gửi trực tiếp qua intent Chia sẻ có read grant đã vào ML Kit trên release: 40 dòng, phân loại Đổi lịch 0,91, 3 mục, bấm Duyệt mở Hộp duyệt. Không có buổi nền khớp nên UI yêu cầu chọn buổi; chưa nhận/Undo các mục này. Fixture ADB ban đầu chỉ có 5 byte; đã thay bằng bản đúng 223012 byte và xác minh SHA/bytes, không quy lỗi đó cho ML Kit. Native test URI sai làm lộ UnsupportedOperationException ngoài SecurityException; đã bổ sung xử lý và giữ regression để chạy lại. UI lỗi không còn in stack trace hoặc đánh dấu xanh các bước chưa xong. Artifact/kết quả native guard cuối xem RELEASE_READINESS_V15.md.

### Chốt QA release sau sửa lỗi

QA APK SHA256 `da8cd6cad40882082a8d7d4e44632c52fc76e39457eb5b96da46cb1e1069c0bf`: build/verify PASS, ba ABI, không dataset hoặc integration_test native plugin; cài riêng cạnh app chính. Native URI sai cold/warm PASS cùng PID, không fatal và Toast đã quan sát. Ảnh change_16 đầy đủ bytes/grant trên đúng APK cuối: 40 dòng, 3 mục, bấm Duyệt vào Review; chưa nhận buổi chưa rõ. Startup lạnh 4474 ms, PSS 108454 KB trong quan sát ngắn; không kết luận hiệu năng dài hạn. Analyzer No issues found (10.7s), Flutter 262/262 (72s), backend 22/22. Bằng chứng build/releases/qa-release-final-summary.json; giới hạn và production candidate xem RELEASE_READINESS_V15.md. Camera QR, micro, notification reboot và UI nhóm hai thiết bị vẫn chưa PASS.

### Artifact production cuối

`build/releases/MyFlow-V15-production-unsigned.apk`: build/verify cấu trúc PASS, SHA256 `53d84d042f4b0403896c5d56153e12a8280f893a2f4bb5c0a5f40313de7d0d67`, ba ABI, package production, không dataset/integration plugin/marker QA đã kiểm tra. UNSIGNED, chưa cài/chạy trên điện thoại; ký chính thức BLOCKED, không coi build là runtime PASS. QA APK có package/chữ ký riêng và đã chạy native ở trên. Pubspec/test config đã khôi phục, lock bổ sung graph integration_test; không đổi phiên bản dependency đã có; log/hash/scope ở build/releases/release-final-summary.json và RELEASE_READINESS_V15.md. Production/schema/hosting không thay đổi.

## Kiểm tra sau merge origin/main ddbb690

Đã gộp UI/widget từ main vào bản V15 commit 8dcf2d4. Giải quyết 8 conflict (7 Dart và pubspec.lock): giữ logic OCR/Voice/Review/Undo/session/task/nhóm của V15, chuyển icon sang AppIcons theo main; AccountScreen dùng Quicksand mới. So sánh token sau chuẩn hóa icon/format xác nhận logic của cả 7 file Dart không bị thay thế. Các test/native fixture dùng icon đã được chuyển cùng adapter, không xóa hoặc nới assertion.

- PASS: flutter analyze --no-pub, No issues found, 117.5s; build/merge-analyze.log.
- PASS: targeted regression 18/18, 10s; build/merge-targeted.log.
- PASS: full Flutter 262/262, 117s, concurrency=1; build/merge-flutter-full.log.
- Dependencies: giữ nguyên phiên bản trong lock của main, thêm lại 6 package dev/transitive cần cho integration_test. Google Fonts/Font Awesome đã resolve; không nâng runtime dependency ngoài main.
- Android: PASS assembleDebug (451.2s), build/merge-android-build.log; APK build/merge-validation/MyFlow-V15-merged-QA-debug.apk, SHA256 ec1bf69880e8d12324c58c4c35abf488a98ef32c8fe534ec2d1a585dc0afb7ea; đã kiểm package vn.myflow.myflow.qa và ZIP CRC. Chỉ tạo debug QA, không cài trên máy, không thay app chính. Kết quả build không thay thế runtime.
- Backend: không có thay đổi trong merge này, không chạy lại PostgreSQL suite; 22/22 trước merge là bằng chứng lịch sử của cùng backend source.
- Chưa chạy lại native trên thiết bị hoặc build release sau thay đổi UI/widget. Các APK release/hash và native ảnh trong báo cáo trước thuộc source trước merge; cần nghiệm thu lại trước phát hành.
