# Nghiệm thu hai tài khoản Android — điện thoại thật + máy ảo

Trạng thái ngày 28/10/2026: đã chạy hai tài khoản trên Samsung SM-A115F Android 12 (ARM32) và emulator Medium_Phone Android 12 (x64), theo lựa chọn được người dùng chấp thuận. Vòng cuối đạt 18/18 mốc, không có mốc failed. Bằng chứng lọc secrets: `build/qa-native-result.json`, `build/qa-build-manifest.json`, `build/qa-screen-B.png` (artifact local, không commit).

Bài chạy dùng entrypoint riêng `lib/qa_backend_main.dart`, API local + PostgreSQL thử nghiệm, SQLite/sqflite và đọc trực tiếp FlutterSecureStorage/Keystore trên cả hai thiết bị; có mount màn GroupOnlineV15Screen thật. Controller tự thực hiện thao tác REST và ghi lịch sau hành động QA được định sẵn, không mô phỏng bấm mọi nút/đối thoại của người dùng. Đã xác minh tạo nhóm từ emulator, pending bị chặn trước duyệt, duyệt, mặc định không chia sẻ, busy/free từ event SQLite được chọn, task không hạn, gợi ý/chốt hẹn, RSVP và lịch local, sửa lịch/recheck, thu hồi, loại thành viên, refresh/lưu phiên/logout/401. Các kiểm tra giao diện và phần cứng dưới đây còn cần nghiệm thu thủ công.

Runner `flutter test integration_test/...` ban đầu không hoàn tất do build/USB/debugger và timeout phối hợp; không ghi nhận runner đó là pass. Một vòng standalone trước đã đạt luồng nhóm; vòng bổ sung từng dừng ở ApiException chưa xác định nguyên nhân. Sau khi giải phóng tài nguyên và reset QA, vòng cuối đạt đủ 18 mốc kể cả Keystore. Máy 8GB RAM từng còn khoảng 600 MB và emulator bị System UI ANR; ảnh màn A không được chụp ở vòng cuối vì QA không foreground. Không coi lần chạy thành công này là bằng chứng ổn định lâu dài.

Server/schema QA đã được dọn bằng shutdown có kiểm tra tên schema; dừng bridge, xóa riêng reverse port 18080 và tắt emulator QA để trả RAM. App chính cùng dữ liệu người dùng không bị cài đè. APK QA vẫn là package riêng.

Dùng backend thử nghiệm/clone đã áp migrations, dữ liệu thử, và hai bản Flutter build có API_BASE_URL trỏ cùng backend thử nghiệm. Tuyệt đối không dùng Render production để tạo dữ liệu test trong phiên này. Chỉ cài app khi đã xác định đúng application id và giữ nguyên dữ liệu app đang dùng; dùng package suffix riêng cho bản QA nếu cần.

Checklist thủ công bổ sung (chưa đánh dấu tất cả pass):

1. A đăng ký/đăng nhập trên máy A; B trên máy B. A tạo nhóm, tạo lời mời 24h; B quét/nhập MFG token. B phải thấy đang chờ duyệt; thử truy cập API busy/free trước duyệt phải bị từ chối. A duyệt B.
2. Cả hai giữ mặc định không chia sẻ: giờ chung không giả định là free. Mỗi máy tạo event chứa notes nhạy cảm qua nhập tay; thử thêm một event OCR/Voice qua hộp duyệt và một Diff. Không đổi hành vi các luồng này.
3. A/B bật chia sẻ, chỉ chọn event được phép. Kiểm tra JSON qua công cụ test không có title/notes/ảnh/location/transcript; không log Bearer/refresh/invite token. Event ngoài scope không gửi. Task có deadline không tự thành busy.
4. Mở nhóm: last-updated thay đổi sau tải thành công; gợi ý chỉ có khi mọi người known free. A chốt hẹn; B nhận lời. Không tự xuất hiện trong lịch riêng trước khi bấm thêm; thêm hai lần không nhân đôi event trên máy.
5. Sửa lịch SQLite trên B khi ở tab Lịch. Sau debounce 2s và lần refresh/poll trên A, busy/free đổi. Kiểm tra availability lại của hẹn đã chốt; có thể cần xem lại nếu busy (busy có thể bao gồm chính hẹn đã thêm), không suy diễn nội dung lịch cá nhân.
6. Tắt mạng B rồi tắt chia sẻ: local phải dừng upload, UI nói rõ thu hồi server còn pending. Nối mạng, bấm thử lại; lần đọc mới trên A không còn snapshot B. Không tuyên bố xóa dữ liệu người khác đã chụp/lưu.
7. A thu hồi invite: C/tài khoản khác không dùng lại được. Token hết hạn/max uses cũng bị từ chối. A loại B: mọi endpoint nhóm từ B bị từ chối và snapshot cũ bị xóa; code cũ không tự cho vào lại.
8. Hết hạn access/refresh rotation đồng thời: chỉ một refresh từ Flutter; logout trên B chặn access ngay ở backend. Logout-all từ A thu hồi mọi phiên tài khoản A. Đổi account trên cùng máy không tái dùng consent của account trước.
9. Thử offline/resume và màn nhóm đóng: không polling vô hạn; dữ liệu cũ có thời điểm, không cho chốt từ cache lỗi. Snapshot quá 24h là unknown.
10. Kiểm tra N8 Chiến/Mơ/Hẹn hội, wallpaper và Nền nhà độc lập, tạo/sửa/xóa Lịch/Việc, task không hạn, Diff Undo, OCR review và Voice quyền mic trên cả hai máy. Desktop unit tests không chứng minh native OCR/mic/notifications hoạt động trên thiết bị.

Bằng chứng cần ghi: serial/model/Android version của từng máy (không công bố định danh riêng nếu chia sẻ báo cáo), build commit, URL QA không có secrets, bước pass/fail, timestamps, lỗi tái hiện, log đã lọc token. Production gate còn cần clone schema thật và kiểm tra tương thích trước khi deploy.

## Bổ sung nghiệm thu pilot ngày 28/10/2026
Đợt tiếp tục ADB chỉ thấy Samsung Android 12; không chạy lại hai UI trên emulator trong lúc build vì môi trường 8GB đã từng ANR. Bằng chứng 18 mốc ở trên thuộc giai đoạn trước, controller không thay được thao tác UI. Đã chạy native ML Kit 52 PNG, màn Review bằng gesture và bốn tab; vòng 3/3 đã đạt, bản benchmark reorder raw OCR bị loại do giảm chỉ số. Vòng native/source và release startup cuối xem phần chốt bên dưới. Không có người nói/quét QR/quan sát nhắc trong phiên tự động.

### Checklist thao tác cụ thể trên bản QA

Mỗi bước ghi PASS/FAIL/chưa chạy, model/Android, phiên bản APK và thời gian. Chỉ dùng account/email/dữ liệu thử. Mở local QA server theo backend/README, reverse port18080 trên từng thiết bị; tuyệt đối không tạo tài khoản test trên Render. Camera/micro chỉ dùng khi bạn chủ động bấm và chấp thuận.

1. **Hai UI tài khoản/nhóm:** A và B mở bản QA, đăng ký/đăng nhập qua form. A tạo nhóm, mở lời mời 24h. B quét QR bằng camera hướng vào màn A (thử cả từ chối/cấp quyền) và phải thấy pending. Trước duyệt không thấy roster/busy-free. A bấm duyệt; B refresh/resume thấy nhóm. Thu hồi mã rồi dùng lại phải bị chặn. Thử mã hết hạn trên test backend, không đổi giờ điện thoại cá nhân.
2. **Busy/free:** cả hai mặc định tắt; chưa đủ consent không có gợi ý giả là free. A tạo lịch 09–10, B 10–11 ngày mai, nội dung riêng phân biệt, chọn rõ event được chia sẻ. Mở nhóm/refresh, tìm khung cả hai rảnh, A chốt. B mở UI nhận lời, chọn thêm vào lịch cá nhân và xác nhận; bấm thêm lần nữa không nhân đôi. Lịch người khác không tự được ghi. Đổi lịch ở tab Lịch, chờ debounce và refresh/poll nhóm, giờ chung phải đổi.
3. **Offline/reconnect/revoke/account:** bật chế độ máy bay trên B bằng tay; thử refresh/chốt, phải có trạng thái lỗi/cũ, không báo thành công. Tắt consent offline phải dừng upload local và báo pending server. Nối mạng, retry thu hồi, A refresh thấy unknown. Đổi account trên B: consent/scope/backup của account cũ không áp dụng, request đang chờ không gửi bằng token mới. A loại B, B mở lại nhóm phải bị từ chối.
4. **OCR chat/Diff:** trên QA tạo Kinh tế lượng thứ Năm 12:45–15:05 phòng B1-305, lặp từ 01/10/2026 đến 03/01/2027; dùng bảng tiết UEH trong cài đặt. Chọn ảnh change_16 qua +Tạo→Ảnh. Đối chiếu riêng 15/10 đổi B2-402, 22/10 nghỉ, 25/10 học bù 07:10–09:30 N2-201; không nhận câu hỏi/nhắc thành mục trùng. Nhận một mục rồi Undo: lịch và hộp duyệt trở lại trạng thái trước. Chọn lại cùng tin không nhân đôi thay đổi đã áp.
5. **Mâu thuẫn/ngày tương đối:** change_18 có C2-206/C2-208 phải cảnh báo, không bulk accept. change_19 không có ngày nguồn phải Sửa ngày đúng theo ngày nhận tin 21/10/2026 (mai=22, mốt=23), không lấy ngày import hôm nay. Thử change_12/13 có nhiều hạn/đối tượng: tự đối chiếu từng task, chưa đánh dấu đạt nếu vẫn trích hạn cũ hoặc nhầm task. Kiểm cả ảnh chụp camera thật, không chỉ PNG sạch.
6. **Voice:** nói “Ngày 29 tháng 10 lúc bảy giờ tối họp nhóm ở thư viện”; kiểm ngày/giờ/tên/nơi trước nhận. Nói “Ngày 29/10/2026 môn Kinh tế lượng đổi phòng sang B2-402”; phải vào review đổi buổi, không tạo event thường. Thử im lặng, từ chối mic, gói vi-VN offline không có; chỉ dùng cloud sau đồng ý, không tự chuyển khi lỗi. Sửa transcript sai rồi Nhận/Undo. Ghi kết quả nhận giọng thực tế, không thay bằng gõ câu mẫu để báo pass.
7. **Nhắc/lặp/không hạn:** tạo event nhắc trước 5 phút, giữ app nền/tắt màn và quan sát thông báo đúng nội dung; thử hành động Đã thấy. Tạo nhắc rồi reboot thiết bị thử, kiểm khôi phục. Kiểm tiết kiệm pin/Doze và Android13+ cấp/từ chối POST_NOTIFICATIONS. Không đổi giờ máy cá nhân để giả lập. Tạo việc không hạn, đóng/mở app và sync: vẫn không có deadline/busy; đánh dấu xong/undo, recurring exception chỉ ảnh hưởng một lần.
8. **N8/themes:** ở Hôm nay/Lịch/Việc/Nhóm mở drawer, dialog, review, event/task editor với nền sáng/tối và wallpaper. Đổi Nền nhà phải chỉ đổi scene, không thay wallpaper toàn app. Tạo meeting có group link để kiểm Hẹn hội, có deadline để kiểm Chiến, rảnh để kiểm Mơ. Không có ô PNG đen/lỗi decode, chữ/nút vẫn đọc được. Chạy qua nhiều lần foreground/background, ảnh lớn và theo dõi crash/nóng máy.
9. **Nâng cấp dữ liệu:** chỉ trên máy/backup thử được cấp phép, export/restore trước; cài candidate đúng chữ ký trên bản sao dữ liệu v7 cũ, kiểm event/task/notes/recurrence/sources giữ nguyên. Không uninstall hoặc clear app chính để ép cài. Chạy pilot nhiều ngày và ghi conflict/xóa/sync trên hai máy; unit fixture không chứng minh dữ liệu thật đã an toàn.

### Chốt native source cuối

Samsung SM-A115F Android 12: flutter drive chạy 3/3 PASS sau khi người dùng mở khóa; log build/pilot-drive-final.log, APK test cố định build/pilot-native-tests.apk và build/pilot-native-final-summary.json. Vòng trước khi mở khóa timeout không được tính PASS. Driver cleanup sandbox QA làm raw JSON vòng cuối không còn; chỉ số OCR 223/315 đúng dấu và 250/315 bỏ dấu là baseline riêng, không phải metric mới. Native test gồm ML Kit 52 PNG, UI Review Nhận/Undo và bốn tab; chưa phải camera/gallery→Review toàn luồng hoặc UI nhóm hai máy.

### Kiểm tra release phát hiện lỗi mới

Full Flutter sau sửa UI lỗi OCR: 262/262 PASS, 72s. Ảnh change_16 gửi trực tiếp qua intent Chia sẻ có read grant đã vào ML Kit trên release: 40 dòng, phân loại Đổi lịch 0,91, 3 mục, bấm Duyệt mở Hộp duyệt. Không có buổi nền khớp nên UI yêu cầu chọn buổi; chưa nhận/Undo các mục này. Fixture ADB ban đầu chỉ có 5 byte; đã thay bằng bản đúng 223012 byte và xác minh SHA/bytes, không quy lỗi đó cho ML Kit. Native test URI sai làm lộ UnsupportedOperationException ngoài SecurityException; đã bổ sung xử lý và giữ regression để chạy lại. UI lỗi không còn in stack trace hoặc đánh dấu xanh các bước chưa xong. Artifact/kết quả native guard cuối xem RELEASE_READINESS_V15.md.

### Chốt QA release sau sửa lỗi

QA APK SHA256 `da8cd6cad40882082a8d7d4e44632c52fc76e39457eb5b96da46cb1e1069c0bf`: build/verify PASS, ba ABI, không dataset hoặc integration_test native plugin; cài riêng cạnh app chính. Native URI sai cold/warm PASS cùng PID, không fatal và Toast đã quan sát. Ảnh change_16 đầy đủ bytes/grant trên đúng APK cuối: 40 dòng, 3 mục, bấm Duyệt vào Review; chưa nhận buổi chưa rõ. Startup lạnh 4474 ms, PSS 108454 KB trong quan sát ngắn; không kết luận hiệu năng dài hạn. Analyzer No issues found (10.7s), Flutter 262/262 (72s), backend 22/22. Bằng chứng build/releases/qa-release-final-summary.json; giới hạn và production candidate xem RELEASE_READINESS_V15.md. Camera QR, micro, notification reboot và UI nhóm hai thiết bị vẫn chưa PASS.

### Artifact production cuối

`build/releases/MyFlow-V15-production-unsigned.apk`: build/verify cấu trúc PASS, SHA256 `53d84d042f4b0403896c5d56153e12a8280f893a2f4bb5c0a5f40313de7d0d67`, ba ABI, package production, không dataset/integration plugin/marker QA đã kiểm tra. UNSIGNED, chưa cài/chạy trên điện thoại; ký chính thức BLOCKED, không coi build là runtime PASS. QA APK có package/chữ ký riêng và đã chạy native ở trên. Pubspec/test config đã khôi phục, lock bổ sung graph integration_test; không đổi phiên bản dependency đã có; log/hash/scope ở build/releases/release-final-summary.json và RELEASE_READINESS_V15.md. Production/schema/hosting không thay đổi.

## Phạm vi sau merge UI/widget từ main

Các bằng chứng native/release ở trên được thu trước merge `ddbb690` vào `8dcf2d4`. Sau merge, UI dùng AppIcons/Font Awesome và Quicksand, Android widget có thay đổi mới. Chưa chạy lại trên hai thiết bị; không chuyển các bài camera/micro/notification hoặc release runtime thành PASS. Kết quả compile/regression hậu merge xem VALIDATION.md.
