# Audit kiến trúc backend MyFlow V15

Ngày 28/10/2026. Nội dung audit được lập trước khi chỉnh code; bản này sửa encoding UTF-8 và bổ sung kết quả xác minh. Backend ZIP là source API đang dùng theo xác nhận của chủ dự án. Đối chiếu PDF V15 26/10/2026 đủ 6 trang.

## Ranh giới yêu cầu
Giữ FastAPI + PostgreSQL + SQLite; không tạo Firebase. Đề xuất Firebase/Firestore trong PDF là nội dung tài liệu tham khảo, không thay thế yêu cầu hiện tại. Không đổi hosting, không dùng dịch vụ trả phí, không dùng secrets ZIP để thử nghiệm, không thực thi migration/deploy trên production. OCR/Voice/Diff/Lịch/Việc/N8/themes giữ các module và dữ liệu hiện có.

## Kiến trúc trước nâng cấp
- Flutter/Riverpod -> Repo -> SQLite `myflow.db`, schema version 7. Event/Task tách biệt; sources/extractions, recurrence exceptions, teams/members/asks/replies, settings, issued_codes, moments và week_labels trên máy.
- OCR/Voice/parser -> review -> cùng model -> SQLite. Diff/Undo/recurrence expansion, busyOccurrences, N8 và theme logic tái sử dụng.
- ApiClient HTTP REST Bearer, timeout 75s, base URL từ dart-define API_BASE_URL, mặc định https://myflow-backend-kpei.onrender.com. SessionStore qua secure storage.
- SyncService so khớp fingerprint ba chiều, local thắng khi cả hai sửa; lịch private và task không hạn bị bỏ qua; không upload OCR/ảnh/Voice. Không có row version/tombstone tin cậy cho sync cá nhân. Không được dùng payload backup cá nhân (title/notes) làm payload nhóm.
- FastAPI main.py/routes.py/schemas.py/security.py; psycopg SQL tham số hóa, transaction theo thao tác. CRUD cá nhân kiểm tra ownership; nhóm kiểm tra creator/active membership/admin. Các file JS trong ZIP là dấu vết cũ, không được Python import.

## API Flutter có đường gọi
| Nhóm | API | Đường gọi |
|---|---|---|
| Auth | POST /auth/register, /auth/login | AuthApi -> AuthController -> auth_screen |
| Tài khoản | GET/PATCH /users/me | refreshMe/updateName -> account_screen |
| Task | GET/POST /tasks; PATCH/DELETE /tasks/{id} | SyncService khi user bật/chạy sync |
| Event | GET/POST /events; PATCH/DELETE /events/{id} | SyncService khi user bật/chạy sync |
| Nhóm online | GET/POST /groups; POST /groups/join; GET /groups/{id}/members; DELETE /groups/{id}, /groups/{id}/members/{uid} | online_groups_screen/GroupsApi |
| Chỉ có wrapper, chưa thấy UI gọi | GET /groups/{id}; PUT /users/me/settings | GroupsApi.get/AuthApi.putSettings |
Profile, logs, reminders server, shared calendars, proposals/history, swap, workplaces, planning, user-devices có trong backend nhưng chưa thấy caller Flutter. Có wrapper không chứng minh API đã chạy trong một phiên người dùng thật.

OpenAPI công khai trên Render trả HTTP 200, version 1.0.0, route trùng các nhóm trong ZIP; TaskCreate công khai yêu cầu title và due_at. GET / ban đầu timeout lúc service thức dậy. Không đăng nhập hay tạo dữ liệu thử trên Render. Chưa có network trace trên điện thoại; chưa chứng minh source/commit/schema live giống hoàn toàn ZIP.

## Cấu hình và deployment
- db.py đọc DATABASE_URL; .env ZIP chứa PORT, DB_USER, DB_PASSWORD, DB_HOST, DB_PORT, DB_NAME, JWT_SECRET, thiếu DATABASE_URL; DB_HOST trong ZIP được xác nhận là loopback, không chứng minh host production. JS đọc DB_* nhưng không phục vụ FastAPI. Không tự ghép hoặc dùng các credentials đó.
- Source không có render.yaml, Dockerfile/Procfile, SQL DDL hoặc migration; không xác nhận được host PostgreSQL production, region, plan, start command, SSL, backups từ ZIP.
- Không có DATABASE_URL/JWT_SECRET/TEST_DATABASE_URL trong process môi trường lúc audit. Công cụ config_check chỉ báo presence/host class/SSL, không in giá trị.
- ZIP .env/.git/cache không được chép vào backend mới. Gitignore bao phủ secrets và artifact test. Chưa commit hoặc push.

## Vấn đề đã phát hiện
1. TaskCreate bắt buộc due_at; Flutter bỏ task không hạn khi sync, không pull được task thiếu hạn.
2. JWT 60 phút, chưa refresh/revoke/logout server; logout Flutter chỉ xóa local. Login không throttle/dummy verify/password upper bound.
3. PATCH /users/me trả RETURNING * có thể lộ password_hash. Cần filter response.
4. Invite code tĩnh trong groups, member đọc được; join active ngay, không expiry/revoke/approval. Không đáp ứng A10/A11 của PDF.
5. Event/due_at naive trong khi task deadline/time-log/reminder aware; không được tự giả định dữ liệu cũ là UTC.
6. Nhóm online mới có roster/invite, chưa có consent/availability/chốt hẹn thật. Luồng offline code không phải cloud sync.
7. Tests ZIP chỉ mocks/unit, dependencies chưa pin; không chứng minh schema production.

## Phần tái sử dụng và thay đổi database
Giữ nguyên mọi bảng legacy và id. Migration runner ghi catalog baseline thật tại thời điểm chạy, checksum, advisory lock, transaction, lock/statement timeout; không stamp baseline giả và không drop/recreate bảng legacy. Công cụ chỉ cho apply vào database tên myflow_test ở loopback; không chạy khi API startup.

| Migration | Thay đổi | Dữ liệu cũ |
|---|---|---|
| 001 | tasks.due_at DROP NOT NULL, index user/due/id | Không sửa row/id/thời điểm |
| 002 | auth_sessions, refresh_tokens, auth_rate_limits | Không đổi password/user |
| 003 | group_invites, group_join_requests, availability_shares, group_meetings, meeting_responses | Không xóa code/group/member cũ; code tĩnh không còn được dùng để join |

Baseline tự chụp columns/types/nullability, constraints và indexes. ZIP thiếu DDL nên fixture legacy_core_fixture.sql chỉ là schema lõi đại diện dùng cho tests, không phải bản sao production và không đủ dựng lại toàn bộ backend cũ. Trước production phải lấy schema-only dump từ nguồn có thẩm quyền, đối chiếu constraints/defaults/triggers/extensions, backup và restore thử trên clone. Migrations chưa được chứng minh trên clone production.

## Thiết kế và phần triển khai
- Access JWT 15 phút có sid; session 30 ngày. Refresh token opaque ngẫu nhiên, DB chỉ SHA-256; rotate có khóa session, token cũ giữ used_at; phát hiện reuse commit revoke cả session trước khi trả 401. Mọi request kiểm tra session live; logout/logout-all/session revoke ràng buộc owner. Sid-less JWT mặc định bị từ chối; ALLOW_LEGACY_ACCESS_TOKENS chỉ dành rollout tạm có chủ đích.
- Login/register/refresh/invite throttle bằng PostgreSQL, account/IP hash HMAC, cửa sổ 15 phút; unknown email vẫn Argon2 dummy verify; lỗi đăng nhập giống nhau. Peer IP lấy transport, không tự tin header giả. Khi deploy phải kiểm tra cấu hình trusted proxy của Uvicorn/Render để Request.client đúng nguồn.
- Lời mời hash token, 24h mặc định/tối đa 7 ngày, max uses, revoke; request join là pending trong bảng riêng; admin duyệt mới active. QR chỉ mang token. Member không lấy token từ group response. Bị loại không thể dùng code cũ vào lại; snapshots bị xóa.
- Consent mặc định false, phạm vi event chọn rõ trên Flutter, tách theo account/group. Khi đổi account, quyền bật backup cá nhân cũ cũng bị tắt để hỏi lại. Dùng recurrence/exception SQLite, không biến deadline task thành busy. Chỉ gửi bitmap b/f/?, UTC window, schema version, resolution, capture timestamp. Không gửi title/notes/ảnh/vị trí/transcript; không tự đọc lịch thiết bị.
- Availability CAS version chống publish/revoke cũ; snapshot hết hạn tối đa 24h. Người chưa chia sẻ/expired/không phủ window là unknown, không free. API common chỉ trả aggregate free/unknown counts và revision, không lịch gốc. Gợi ý yêu cầu mọi người known free; chốt hẹn admin kiểm lại revision và current snapshot trong transaction.
- Hẹn có UTC/IANA timezone, RSVP từng user, không ghi lịch cá nhân người khác. Flutter có xác nhận riêng thêm vào SQLite, id ổn định chống thêm lặp trên cùng máy. Việc lưu snapshot không thể chứng minh user đã gặp nhau.
- Khi mở/resume nhóm tải REST; polling 45s khi màn hiện với backoff tối đa 360s; refresh tay. SQLite thay đổi debounce 2s, chỉ gửi scope đã cho phép và bitmap đổi, retry tối đa 3 lần. Không tự bật lại consent khi server đã revoke. Offline có last successful timestamp; gợi ý cũ không cho chốt. Thu hồi offline dừng upload local và hiển thị pending trên server.
- Timestamp mới dùng UTC aware và timezone IANA; connection PostgreSQL UTC. API legacy vẫn giữ local naive để không làm lệch giờ Flutter cũ. Chuyển dữ liệu legacy sang timestamptz/row version cá nhân là gate riêng cần mapping timezone có bằng chứng, không tự convert theo múi giờ máy chạy migration. ID nhóm mới UUID; ID legacy int được giữ.

## Milestones và nghiệm thu
M0 báo cáo/source/API/config; M1 migrations + task không hạn; M2 sessions; M3 invite/approval; M4 availability/meeting + Flutter; M5 tests; M6 hai tài khoản Android (người dùng đã chấp thuận một điện thoại thật + một emulator). Kết quả thực tế và các giới hạn còn lại ở VALIDATION.md. Không gọi milestone hoàn tất production chỉ vì test fixture pass.

## Nguồn kỹ thuật
- RFC 9700, refresh rotation/replay: https://www.rfc-editor.org/rfc/rfc9700.html
- PostgreSQL timestamps/timezone: https://www.postgresql.org/docs/current/datatype-datetime.html

## Bổ sung nghiệm thu pilot ngày 28/10/2026
Không audit lại toàn bộ hoặc truy cập production trong đợt tiếp tục. Rà phần tồn đọng theo VALIDATION/ANDROID_TWO_DEVICE_QA: schema production/Render/timezone legacy vẫn BLOCKED. Sửa race invite bị xóa giữa lookup/lock ->404, có regression. Bổ sung ràng buộc account cho client Flutter để request/response cũ không đi qua tài khoản mới. Pytest cuối 22 passed trên PostgreSQL thử nghiệm. Chi tiết APK, bảo mật và gate: RELEASE_READINESS_V15.md.

### Chốt native source cuối

Samsung SM-A115F Android 12: flutter drive chạy 3/3 PASS sau khi người dùng mở khóa; log build/pilot-drive-final.log, APK test cố định build/pilot-native-tests.apk và build/pilot-native-final-summary.json. Vòng trước khi mở khóa timeout không được tính PASS. Driver cleanup sandbox QA làm raw JSON vòng cuối không còn; chỉ số OCR 223/315 đúng dấu và 250/315 bỏ dấu là baseline riêng, không phải metric mới. Native test gồm ML Kit 52 PNG, UI Review Nhận/Undo và bốn tab; chưa phải camera/gallery→Review toàn luồng hoặc UI nhóm hai máy.

### Kiểm tra release phát hiện lỗi mới

Full Flutter sau sửa UI lỗi OCR: 262/262 PASS, 72s. Ảnh change_16 gửi trực tiếp qua intent Chia sẻ có read grant đã vào ML Kit trên release: 40 dòng, phân loại Đổi lịch 0,91, 3 mục, bấm Duyệt mở Hộp duyệt. Không có buổi nền khớp nên UI yêu cầu chọn buổi; chưa nhận/Undo các mục này. Fixture ADB ban đầu chỉ có 5 byte; đã thay bằng bản đúng 223012 byte và xác minh SHA/bytes, không quy lỗi đó cho ML Kit. Native test URI sai làm lộ UnsupportedOperationException ngoài SecurityException; đã bổ sung xử lý và giữ regression để chạy lại. UI lỗi không còn in stack trace hoặc đánh dấu xanh các bước chưa xong. Artifact/kết quả native guard cuối xem RELEASE_READINESS_V15.md.

### Chốt QA release sau sửa lỗi

QA APK SHA256 `da8cd6cad40882082a8d7d4e44632c52fc76e39457eb5b96da46cb1e1069c0bf`: build/verify PASS, ba ABI, không dataset hoặc integration_test native plugin; cài riêng cạnh app chính. Native URI sai cold/warm PASS cùng PID, không fatal và Toast đã quan sát. Ảnh change_16 đầy đủ bytes/grant trên đúng APK cuối: 40 dòng, 3 mục, bấm Duyệt vào Review; chưa nhận buổi chưa rõ. Startup lạnh 4474 ms, PSS 108454 KB trong quan sát ngắn; không kết luận hiệu năng dài hạn. Analyzer No issues found (10.7s), Flutter 262/262 (72s), backend 22/22. Bằng chứng build/releases/qa-release-final-summary.json; giới hạn và production candidate xem RELEASE_READINESS_V15.md. Camera QR, micro, notification reboot và UI nhóm hai thiết bị vẫn chưa PASS.

### Artifact production cuối

`build/releases/MyFlow-V15-production-unsigned.apk`: build/verify cấu trúc PASS, SHA256 `53d84d042f4b0403896c5d56153e12a8280f893a2f4bb5c0a5f40313de7d0d67`, ba ABI, package production, không dataset/integration plugin/marker QA đã kiểm tra. UNSIGNED, chưa cài/chạy trên điện thoại; ký chính thức BLOCKED, không coi build là runtime PASS. QA APK có package/chữ ký riêng và đã chạy native ở trên. Pubspec/test config đã khôi phục, lock bổ sung graph integration_test; không đổi phiên bản dependency đã có; log/hash/scope ở build/releases/release-final-summary.json và RELEASE_READINESS_V15.md. Production/schema/hosting không thay đổi.
