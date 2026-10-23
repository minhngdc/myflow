BỘ ẢNH MẪU MYFLOW - BẢN v3 (22/10/2026)
=======================================
Bổ sung theo định hướng MyFlow mới (tài liệu 20/10/2026 + prototype HTML).
Tổng: 64 ảnh, 162 dòng nhãn. Dev 41 ảnh / Test 23 ảnh (test = 35,9% theo ảnh).

CÁC FILE
- labels.csv        Nhãn theo mẫu labels_template.csv (1 dòng = 1 buổi/1 mục). Mở bằng UTF-8.
- file_index.csv    Mỗi ảnh 1 dòng: nguồn, mô tả, thế giới dữ liệu, split, nhóm trong 8 loại ảnh của tài liệu (cột nhom_8_loai).
- thay_doi.csv      Nhật ký thay đổi so với v2 (31 dòng "them_dot3", kèm lý do).
- cap_kiem_tra.csv  10 cặp ảnh để thử D1 (nghỉ/dời/bù -> sửa đúng buổi) và D2 (trùng lịch / nguồn mâu thuẫn),
                    có cả cặp "không trùng" để thử báo nhầm.
- tong_quan_dot3.png  Ảnh tổng quan 31 ảnh mới (viền xanh = dev, cam = test).
- doi_chieu_dot2.png  Ảnh đối chiếu đợt 2 (giữ lại để tham khảo).

THƯ MỤC ẢNH
- anh_moi_ghi_de_hoac_them/  15 ảnh đợt 2 (thay hoặc thêm).
- anh_dot2_giu_lai_doi_ten/  6 ảnh đợt 2 giữ lại, đã đổi tên theo quy ước.
- anh_dot3_them_moi/         31 ảnh MỚI của đợt này.
- 12 ảnh gốc của nhóm (change_03/09/14/15, deadline_04/05, poster_event_01/02,
  shift_change_01/02/03, shift_schedule) vẫn ở thư mục Drive của nhóm, không copy lại.

QUY ƯỚC NHÃN
- loai = tiền tố tên file (timetable, exam, change, deadline, shift_change, shift_schedule,
  poster_event, ticket, delivery, bill, appointment, invite).
- thu: 2-7 = Thứ Hai..Thứ Bảy, 8 = Chủ nhật.   han: YYYY-MM-DD hoặc YYYY-MM-DD HH:MM.
- Không có tên người trong nhãn. Bảng ca: "hàng k" = hàng thứ k; hang_demo=k là hàng của người dùng demo.
- ghi_chu dạng key=value; ...  Khoá mới đợt này:
  the_gioi (D = demo theo prototype, T = lớp QT47A, P = giấy KT25A), thieu=tiet|gio_chinh_xac (ô thiếu thông tin),
  mon_khong_ro=true + ung_vien=A|B (tin không nêu môn), mau_thuan=true (nguồn mâu thuẫn),
  anchor_at (thời điểm chụp/nhận để tính "mai/mốt"), khong_dau=true (SMS không dấu),
  xung_dot_voi, ky_vong_app, am_lich, don_khach, cua_mo/bat_dau, ma_ca (chú giải mã ca S/C/T/Đ), bang_tiet.
- Họ tên, MSSV, SĐT, mã đơn/mã vé thật đều đã che bằng ô đen (ảnh tạo mới dùng tên/thương hiệu hư cấu).
- Các ảnh "cùng một gia đình dữ liệu" (vd. tkb_04 + exam_05; change_02 + change_19) nằm CÙNG split để không rò rỉ.

LƯU Ý QUAN TRỌNG
1. Ảnh đợt 3 là ảnh TẠO RA (render + mô phỏng ảnh chụp giấy), chưa phải ảnh thật. Nên bổ sung ảnh thật
   (nhất là ảnh chụp giấy, vé, hoá đơn) trước khi báo cáo số liệu RQ1.
2. Hầu hết loại chỉ có 1-2 ảnh test (riêng thông báo đổi lịch có 7), nên số liệu theo loại ảnh còn rất thô; báo cáo kèm cả số dòng nhãn.
3. Ảnh KHÔNG đưa lên GitHub - chỉ để trong thư mục Drive chung. Trên GitHub chỉ commit labels.csv/file_index.csv nếu nhóm cho phép.
4. Chưa làm: câu lệnh gõ tay cho V3, QR mời "hỏi giờ", ảnh bảng giờ tiết riêng, bảng ca có tên viết trong ô.
