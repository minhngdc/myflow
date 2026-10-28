# MyFlow V15 — nghiệm thu pilot/release Android

> Sau merge UI/widget từ `origin/main` (`ddbb690`) vào bản V15 (`8dcf2d4`): các APK release và bằng chứng native ở mục 7 thuộc source **trước merge**, không đại diện bản giao diện hiện tại. Kết quả hậu merge được ghi ở cuối VALIDATION.md. Cần build release và nghiệm thu thiết bị lại trước phát hành; trạng thái vẫn chưa production-ready.

Ngày 28/10/2026 (Asia/Saigon). **Chưa production-ready.** Đây là candidate đã sửa các lỗi có bằng chứng; không deploy, không kết nối database production, không tạo Firebase hoặc dịch vụ trả phí.

## 1. Các hạng mục đã hoàn tất và checklist

| Trạng thái | Hạng mục | Bằng chứng / giới hạn |
|---|---|---|
| DONE | Backend local: migrations, task không hạn, session, invite/pending/approval, availability/chốt hẹn và quyền thành viên | 22 pytest pass, gồm 15 PostgreSQL HTTP integration tests và regression invite bị xóa giữa lookup/lock. |
| DONE | Flutter regression | 262 tests pass, 72s; bao gồm các module OCR/parser, Voice text, Diff/Undo, Lịch/Việc, N8/themes và sửa lỗi mới. |
| DONE | SQLite v6→v7, task không hạn | Test nâng file v6 có NOT NULL, giữ id/start/due/notes/done_keys; mở v7 và thêm due=null. Không thay schema v7 của người dùng. |
| DONE | Chống request cũ qua tài khoản mới | Test đổi account trong lúc refresh, trong HTTP 200/401 và gọi lại client cũ: chặn upload/token mới/response cũ, không retry nhầm user. |
| DONE | Handoff Hộp duyệt, Nhận/Undo | Widget gesture test tạo ngoại lệ rồi Undo, DB trở lại pending; native cuối 3/3 PASS trên Samsung sau khi mở khóa máy. |
| DONE | PNG đóng gói | Test giải mã từng PNG product bằng Flutter codec, dispose ảnh sau từng lần; không chỉ kiểm tra tên file. |
| PARTIAL | OCR trên ảnh thật | ML Kit native đọc 52 ảnh có sẵn; baseline loại đúng 49/52, chữ đúng dấu 223/315, bỏ dấu 250/315. Không đạt mức tin cậy để tự ghi mọi ảnh. |
| PARTIAL | Voice tiếng Việt | Đã sửa đường text đổi lịch và bảo toàn review; chưa có người nói vào micro để nghiệm thu nhận giọng offline/cloud/permission. |
| PARTIAL | Nhóm hai thiết bị | Giai đoạn trước 18 mốc controller qua máy thật+emulator đạt. Không coi đó là bài thao tác UI hai máy đầy đủ. Phiên này chỉ có một điện thoại thật đang kết nối. |
| PARTIAL | Notification/lặp/N8/wallpaper/Nền nhà | Đã có logic/smoke/PNG tests và sửa receiver; chưa đủ quan sát notification sau reboot, Doze hoặc thay từng theme trên thiết bị. |
| DONE / PARTIAL | Hai APK release build/verify; QA startup/native | QA đã cài riêng, startup và URI cold/warm + OCR→Review đã quan sát. Production unsigned đã build/verify, chưa cài/chạy; ký chính thức và nghiệm thu rộng vẫn BLOCKED. Chi tiết mục 7. |
| BLOCKED | Compatibility production/Render | Chưa có schema-only dump và cấu hình được cấp phép, timezone legacy, backup/restore clone. Không kết nối production để đoán. |
| BLOCKED | Ký production chính thức | Chưa có keystore/alias được chủ dự án chọn. Không tạo khóa thay thế hoặc tự ký production bằng debug key. |
| BLOCKED | Nghiệm thu phần cứng/human | Camera phải hướng vào QR, người nói tiếng Việt, quan sát chuông, Android 13+ và pilot dài hạn cần người/thiết bị phù hợp. |

## 2. Các lỗi đã sửa

- Manifest thiếu ScheduledNotificationReceiver, ScheduledNotificationBootReceiver và ActionBroadcastReceiver: đã khai báo, cùng RECEIVE_BOOT_COMPLETED. Vẫn dùng inexactAllowWhileIdle, không tự xin quyền exact alarm. Đây là sửa cấu hình; chưa tự suy ra notification thực tế đã được giao.
- Release tự dùng debug signing: bỏ fallback production; chỉ QA có flag rõ mới dùng debug key. Production thiếu keystore tạo artifact unsigned. Package production `vn.myflow.myflow`, QA `vn.myflow.myflow.qa`. Production release cấm cleartext HTTP; QA cho loopback có chủ đích. Tắt Android auto backup cho dữ liệu private; export/import do người dùng chủ động vẫn giữ nguyên.
- Màn Nhóm mới chỉ hiện invite dạng chữ: tái sử dụng CodeShareSheet để có QR, copy/share; TTL/revoke/approval vẫn kiểm tra server.
- Voice/gõ nhanh đổi lịch đi nhầm thành sự kiện thường: chuyển thông báo có động từ rõ sang reconciliation, Voice luôn vào review. Không tự nhận Voice kể cả setting auto_accept=1.
- Mục review bị nhận hai lần: transaction SQLite kiểm tra state=pending và ghi dữ liệu/state cùng transaction; nhấn lặp không nhân đôi event/task/exception. Undo trả về pending.
- Hộp duyệt có thể giữ snapshot rỗng trước refresh: nhận danh sách pending mới khi snapshot rỗng; giữ swiper ổn định khi provider refresh. Bulk accept không nhận mục có warn/ask.
- Đổi phòng “từ A sang B” lấy A: lấy phòng ở vế đích. Dedup không gộp hai môn cùng ngày/phòng khác nhau. Giữ dedup tin nhắc thiếu phòng.
- Chat OCR có timestamp là cell thứ hai làm mất nối dòng “đổi / sang phòng”: cho phép nối dòng chat; không áp luật này cho bảng. Bốn output ML Kit thật change_16/17/18/19 được lưu thành regression fixture; không chỉ dùng chữ chép tay.
- Ảnh chứa mai/mốt/tuần sau chưa có mốc ngày rõ: tạo câu hỏi và chặn Nhận cho tới khi người dùng bấm Sửa xác nhận ngày giờ. Không tự đổi timestamp legacy. EXIF/ngày nguồn không chắc vẫn phải kiểm tra thủ công.
- Request chờ refresh hoặc trả HTTP sau account switch: client gắn với user ban đầu, provider tạo client mới khi user đổi; chặn request/response cũ thay vì gửi busy/free hoặc task bằng token user mới.
- Invite/group bị xóa giữa lookup và lock: trả 404 thay vì truy cập None gây 500.

- Màn đọc ảnh từng đưa toàn bộ PlatformException/native stack vào UI và hiển thị xanh tất cả bước ngay cả OCR lỗi: đã thay bằng hướng dẫn chọn lại ảnh, chỉ đánh dấu các bước thực sự xong. Widget regression mô phỏng native converter lỗi, kiểm không lộ chuỗi lỗi, không có dấu check thành công giả và nút Đóng trả reading=false.

Thử tái sắp toàn bộ raw OCR theo tọa độ làm chỉ số giảm xuống 206/315 đúng dấu, 225/315 bỏ dấu, nên đã bỏ thử nghiệm đó. Giữ raw text của ML Kit; chỉ sửa xử lý geometry ở parser chat. Các lần targeted test lỗi setup/timer và native UI chưa tìm thấy nút đều được giữ log; không nới assertion hoặc xóa test để đạt PASS.

- Android nhận ảnh chia sẻ không còn quyền đọc URI: đã tái hiện crash SecurityException ở receive_sharing_intent 1.9.0. MainActivity kiểm tra quyền mở stream trước khi attach plugin hoặc dispatch onNewIntent, từ chối URI lỗi bằng thông báo chọn lại ảnh, đồng thời xử lý grant bị thu hồi giữa kiểm tra và dispatch. Có thêm catch UnsupportedOperationException cho provider từ chối URI sai định dạng (đã tái hiện bằng native regression, không xóa test lỗi). Không xin quyền đọc toàn bộ ảnh. Native regression cold/warm cuối PASS, Toast từ chối URI đã quan sát; build đầu được lưu riêng ở build/releases/before-share-guard. Intent ADB phải có data URI/ClipData để chuyển read grant, không chỉ EXTRA_STREAM.

## 3. Các bài kiểm thử thực tế đã chạy

| Kiểm tra | Kết quả |
|---|---|
| PostgreSQL pytest cuối | PASS 22/22, 58.99s; build/backend-pilot-rerun.log. Một deprecation Starlette/httpx. Lần trước Docker chưa chạy có 4 lỗi môi trường, không tính pass. |
| Flutter full cuối | PASS 262/262, 72s; build/pilot-flutter-final.log, concurrency=1 để tránh thiếu RAM. |
| Account race + API/sync targeted | PASS 14/14; build/account-race-final.log. |
| UI handoff Nhận/Undo | PASS; build/review-ui-final.log; assert ngoại lệ được tạo rồi xóa và pending hồi phục. |
| Native ML Kit + review gestures + bốn tab | PASS 3/3 trên Samsung SM-A115F Android 12, source cuối qua flutter drive; build/pilot-drive-final.log và build/pilot-native-final-summary.json. Vòng trước timeout do máy khóa/tắt màn, không tính PASS. Driver gỡ sandbox QA sau test nên không thu hồi được JSON raw OCR của vòng cuối; không suy ra chỉ số OCR mới từ log bị cắt. |
| Flutter analyze cuối | PASS No issues found, 10.7s; build/pilot-analyze-post-release.log. Một lint braces sau formatter đã được sửa trước kết quả sạch này. Full Flutter 262/262 chạy trước sửa braces tương đương hành vi, không chạy lại toàn suite chỉ vì style. |
| OCR release qua Chia sẻ→Review | PASS đường đi trên đúng release QA cuối: change_16 đủ 223012 byte, SHA khớp nguồn; ML Kit 40 dòng, Đổi lịch 0,91, Duyệt 3 mục mở Hộp duyệt. Không nhận mục chưa ghép được buổi vì dữ liệu QA không có lịch nền tương ứng. Không thay thế camera/gallery/human hoặc độ đúng toàn bộ nội dung. |
| QR camera, Voice micro, notification sau reboot, hai UI nhóm, offline thật | SKIPPED/BLOCKED trong phiên tự động; xem checklist thao tác. |

52 ảnh thực có: dev 32, test 20; 12/64 ảnh trong mô tả dataset chưa nằm ở repo. Các ảnh gắn split=test đã được dùng để chẩn đoán, vì vậy kết quả hiện tại không còn là đo blind holdout. Cần ảnh mới độc lập cho đánh giá OCR pilot. Tỉ lệ trường ở đây là tìm giá trị nhãn trong chữ OCR, **không phải** tỉ lệ toàn bộ event đúng ngày/giờ/môn/phòng hoặc chất lượng micro.

## 4. Những phần vẫn chưa nghiệm thu

Các luồng sau chưa có bằng chứng nghiệm thu đầy đủ, không được tính PASS:

- UI hai tài khoản trên hai thiết bị: camera QR, pending/approve, busy/free, chọn giờ/chốt hẹn, reconnect/revoke/account switch bằng thao tác thực.
- Voice qua micro vi-VN, camera chụp giấy/chat thật, notification nền/reboot/Doze và Android 13+.
- Mọi biến thể N8/theme/wallpaper/Nền nhà, DST/đổi múi giờ và pilot hiệu năng dài hạn; chỉ smoke/logic/PNG và màn Hôm nay đã quan sát.
- OCR toàn bộ đoạn chat nhiều hạn mới/cũ, ghép đúng đối tượng và ngày nguồn; 12 ảnh chưa có, cần bộ mới độc lập. Bốn fixture change_16/17/18/19 không chứng minh mọi cuộc hội thoại đều đúng.
- Nâng cấp bản sao dữ liệu người dùng cũ trên thiết bị và migration clone production. Chưa có schema-only dump hoặc timezone nguồn.

Checklist thao tác từng bước ở ANDROID_TWO_DEVICE_QA.md. APK QA dùng loopback, cần backend thử/reverse cổng trước khi nghiệm thu nhóm; không dùng Render để tạo tài khoản thử.

## 5. Rủi ro bảo mật và dữ liệu

- Chưa chứng minh migration trên DDL thật, constraints/defaults/triggers/extension và dữ liệu production. Fixture lõi không thay được clone. Runner apply vẫn chỉ chấp nhận loopback database tên myflow_test; không auto migrate khi startup.
- API mới UTC aware/IANA; cột legacy naive giữ nguyên. Cần xác định múi giờ nguồn trước chuyển đổi. Lịch lặp local VN đã có tests; DST, di chuyển múi giờ và recurrence trên nhiều thiết bị chưa được chứng nhận.
- Đồng bộ cá nhân vẫn dùng fingerprint/local wins, chưa có row-version/tombstone toàn hệ thống. Cần pilot nhiều thiết bị dài hạn, thao tác conflict/xóa/offline bằng dữ liệu thử.
- OCR vẫn nhầm dấu/phòng/ngày và chưa xử lý đủ mọi cập nhật hạn trong đoạn chat nhiều deadline. Luôn kiểm tra mục được ghép; các case đổi hạn/gia hạn và hội thoại không rõ đối tượng chưa được nghiệm thu end-to-end. Tắt tự nhận trong đợt pilot; không coi OCR/Voice là đầu vào tự động đúng.
- Thu hồi consent offline chỉ chặn local ngay; cần reconnect để server nhận. Không thể xóa bản chụp/đã đọc trên máy người khác. Backend CAS/expiry/race đã được test, UI offline thật chưa đủ.
- Dữ liệu cá nhân phải được export/backup do chủ sở hữu kiểm tra trước nâng cấp. Không uninstall/clear app chính, không cài production candidate đè app đang có; chưa thử upgrade trên bản sao dữ liệu thật được cấp phép.
- Thiết bị thực hiện tại Android 12 ARM32. Android 13+ notification permission, camera/micro, reboot/Doze, nóng máy và crash dài hạn chưa nghiệm thu.

## 6. Điều kiện còn thiếu trước deploy production

1. Chủ dự án cung cấp schema-only dump đã kiểm tra secrets, metadata timezone và thông tin phiên bản PostgreSQL. Restore/kiểm migration trên clone local được cấp phép; bảo toàn rows, backup/restore và rollback được diễn tập. Không đổi runner để tự chạy production.
2. Chủ dự án kiểm Render DATABASE_URL/JWT_SECRET, host/TLS, start command và trusted proxy; chỉ chia sẻ trạng thái, không gửi secrets vào chat/Git. Kiểm cấu hình IP throttle qua proxy thật và tương thích client cũ/mới. API live trước audit là v1.0.0; backend V15 chưa deploy, cần rollout phối hợp.
3. Hoàn tất checklist Android và pilot bằng hai tài khoản/two UI, consent, offline, QR, OCR/Voice/Diff, notifications. Có bằng chứng test và người nghiệm thu.
4. Chọn/backup khóa ký chính thức, package/versionCode và kênh internal distribution; xác nhận chính sách dữ liệu/quyền đang dùng. Build signed production và kiểm apksigner; chưa có phê duyệt deploy trong phiên này.

## 7. APK release và bằng chứng thiết bị

Công cụ: `python tools/build_android_release.py --qa-internal` tạo release AOT từ **lib/main.dart**, package QA, khóa debug chỉ dành nội bộ, base URL loopback 18080. `python tools/build_android_release.py` tạo production main.dart, dùng keystore env nếu được cung cấp; nếu thiếu thì unsigned. Không build qa_backend_main.dart thành release production.

Script loại 4 khai báo dataset khỏi pubspec trong lúc build và khôi phục nguyên bytes trong finally, đồng thời loại integration_test dev plugin khỏi dependency graph tạm thời rồi khôi phục test configuration; chỉ chạy một Flutter build tại một thời điểm. Công cụ dataset được ẩn ở release; OCR camera/gallery thông thường vẫn còn. Không include backend, credentials hoặc test account trong Flutter assets. `verify_android_apk.py` kiểm applicationId, AOT, ZIP CRC, receiver, debug flag, asset dataset và marker QA; apksigner phân biệt unsigned với signed. Kết quả cuối được ghi ở phần chốt artifact bên dưới. Hai lỗi build đã xác định: registrant tham chiếu integration_test trong release (đã tách khỏi graph build) và R8 thiếu 8 lớp Options/Builder của 4 script ML Kit compileOnly không dùng. Đã đối chiếu source plugin 0.15.1, chỉ thêm 8 dontwarn chính xác cho Chinese/Devanagari/Japanese/Korean; không tắt R8 hay cảnh báo Latin. Runtime Latin OCR đã chạy được trên release QA với ảnh change_16; chất lượng và các script không dùng vẫn chưa được chứng nhận. Cảnh báo build còn lại: device_calendar/home_widget dùng KGP và SDK XML tool version lệch; không nâng dependency không liên quan trong phiên này.



### Kết quả QA release cuối

- APK: `build/releases/MyFlow-V15-QA-internal-release.apk`, SHA256 `da8cd6cad40882082a8d7d4e44632c52fc76e39457eb5b96da46cb1e1069c0bf`. Main entrypoint, release AOT ba ABI, package QA riêng, chữ ký debug chỉ để phân phối nội bộ; không phải khóa production. Verify không có lỗi, dataset/integration plugin/marker QA controller không có trong APK; loopback API chỉ có ở QA.
- Samsung SM-A115F Android 12: đã cài bản này, startup lạnh 4474 ms theo ActivityManager, PSS 108454 KB (~106 MiB) sau khoảng quan sát ngắn; foreground, PID sống, không thấy fatal. Đã nhìn màn đăng nhập/onboarding/Hôm nay với N8 và Hộp duyệt. Không suy ra hiệu năng dài hạn từ phép đo này.
- URI lỗi cold/warm: PASS, cùng PID 11479; Toast “Không đọc được ảnh chia sẻ…” nhìn thấy trên screenshot. File `qa-share-invalid.json`, `qa-share-invalid-warm.png`. Các lần FAIL trước sửa vẫn giữ ở before-share-guard/before-uri-provider-guard và log riêng.
- PNG change_16 đủ bytes + grant: Latin ML Kit đọc 40 dòng, 3 mục; bấm Duyệt vào Hộp duyệt. Screenshot `qa-share-valid-image.png`, `qa-release-review-after-image.png`. Không có lịch nền khớp để nghiệm thu apply cho ảnh này; không tự chọn/nhận buổi chưa rõ. Native Nhận/Undo có bài riêng 3/3, không gộp thành nghiệm thu mọi ảnh.
- `qa-release-final-summary.json` gắn bằng chứng với hash APK. Đã xóa duy nhất media row và file staging có SHA khớp fixture; cache ảnh/DB QA và app chính giữ nguyên. Runner valid từ chối dùng lại record đã cleanup; phải chuẩn bị fixture mới nếu cần lặp.

### Artifact production cuối và kiểm tra bảo toàn cấu hình

| Artifact | Package / ký | Dung lượng | Kiểm tra | Thiết bị |
|---|---|---:|---|---|
| `build/releases/MyFlow-V15-QA-internal-release.apk` | `vn.myflow.myflow.qa` / ký debug nội bộ | 138.6 MiB | PASS cấu trúc + chữ ký | Đã chạy Samsung; giới hạn ở trên |
| `build/releases/MyFlow-V15-production-unsigned.apk` | `vn.myflow.myflow` / UNSIGNED | 138.6 MiB | PASS cấu trúc; chữ ký BLOCKED | Chưa cài/chạy, không ghi đè app chính |

Production SHA256 `53d84d042f4b0403896c5d56153e12a8280f893a2f4bb5c0a5f40313de7d0d67`. Bằng chứng `build/releases/manifest.json`, hai file `.verification.json`, `release-final-summary.json`, `qa-build.log`, `build.log`. Cả hai là main.dart release AOT, ba ABI arm/arm64/x64; CRC đúng, không debug kernel, không dataset/backend/.env path hoặc IntegrationTestPlugin; không thấy marker controller QA đã liệt kê. Manifest có ba receiver nhắc, allowBackup=false; production usesCleartextTraffic=false và không có URL loopback QA trong AOT. Đây là kiểm tra cấu trúc/marker cụ thể, không thay thế kiểm toán toàn bộ bảo mật hoặc nghiệm thu chức năng.

Đã đối chiếu hash APK với manifest, production được build sau QA cuối. Pubspec khôi phục đúng bytes của bản trước build, dev dependency integration_test và cấu hình test đã trả lại; pubspec.lock giữ thêm sáu SDK/dev-transitive packages cần cho integration_test, không đổi phiên bản dependency đã có. Không xóa hoặc nới assertion. Artifact trước sửa giữ riêng chỉ để chẩn đoán, không phát hành. Chưa deploy backend, migrate production, tạo Firebase, đổi hosting hay kết nối trả phí.

## 8. Những thao tác cuối bạn cần thực hiện

- Dùng riêng APK QA khi đã xác minh package; giữ app chính và backup cá nhân nguyên vẹn. Làm checklist chi tiết trong ANDROID_TWO_DEVICE_QA.md, ghi PASS/FAIL từng bước cùng ảnh/log đã lọc secrets.
- Cung cấp 12 ảnh dataset còn thiếu nếu muốn đo đủ bộ 64, và một nhóm ảnh/giọng mới chưa dùng để chỉnh luật. Với ảnh chỉ có “mai/mốt”, cho biết ngày nhận tin thật; không dùng ngày import để kết luận.
- Cung cấp schema dump an toàn theo mục 7; cấu hình keystore cục bộ qua MYFLOW_KEYSTORE_PATH, MYFLOW_KEY_ALIAS, MYFLOW_STORE_PASSWORD, MYFLOW_KEY_PASSWORD (không paste giá trị vào chat hoặc commit).
- Chỉ sau khi vượt các gate trên mới phê duyệt migration/deploy/hosting; hiện không có thay đổi production nào cần rollback.

### Cung cấp schema an toàn

Bạn tự xuất bằng account được cấp quyền, từ máy/mạng đã được phép. Ví dụ (password nhập tương tác, không đưa vào command hoặc chat):

```powershell
pg_dump --schema-only --no-owner --no-privileges --no-comments --host=<HOST> --port=5432 --username=<ROLE> --dbname=<DB_NAME> --password --file=myflow-schema.sql
```

Dùng TLS đúng cấu hình provider. Không gửi .env, DATABASE_URL, JWT_SECRET, pgpass hoặc dump có rows. Trước khi cung cấp SQL, kiểm function bodies, foreign server/user mappings/options có chứa credential thì redact giá trị; ghi rõ phần đã redact. Gửi thêm version PostgreSQL, extensions, schemas đang dùng và mô tả timezone theo từng cột (không đoán UTC từ múi giờ máy). Chỉ review SQL như dữ liệu cấu trúc; không thực thi câu lệnh bất kỳ từ tài liệu trên production.
