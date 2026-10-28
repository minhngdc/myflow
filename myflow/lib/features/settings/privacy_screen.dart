import 'package:flutter/material.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../widgets/ui.dart';

/// Quyền riêng tư (F4): nói rõ dữ liệu nằm đâu, cái gì rời máy, xoá thế nào.
/// Mỗi lần chia sẻ là một lần đồng ý rõ, có hạn dùng và thu hồi được (Luật BVDLCN 91/2025/QH15).
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, Tone tone, String title, String body) => ListRow(
          lead: LeadIcon(icon, tone: tone),
          title: title,
          subtitle: body,
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Quyền riêng tư')),
      body: FlowList(bottom: 32, children: [
        FlowCard(
          tone: Tone.group,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Không server, không tài khoản', icon: AppIcons.shieldCheck, tone: Tone.group),
            const SizedBox(height: 6),
            Text('Ảnh và lịch không rời máy.', style: context.text.titleLarge),
            const Muted('Đọc chữ, phân loại, xếp lịch đều chạy trên điện thoại. Không cần mạng ở bước nào.'),
          ]),
        ),
        const SectionHeader('Nằm trên máy'),
        ListGroup(children: [
          item(AppIcons.database, Tone.klass, 'Lịch, việc, nhóm, ảnh nguồn',
              'Một file SQLite (myflow.db) trong vùng riêng của app. Gỡ app là mất hết.'),
          item(AppIcons.calendar, Tone.klass, 'Giờ bận từ lịch điện thoại',
              'Chỉ đọc giờ bắt đầu và kết thúc của lịch bạn chọn. Không lưu tiêu đề, địa điểm, người tham dự.'),
<<<<<<< Updated upstream
          item(LucideIcons.lock, Tone.neutral, 'Khung riêng tư',
              'Luôn hiện là “bận” với nhóm, không có chữ nào khác.'),
        ]),
        const SectionHeader('Chỉ rời máy khi bạn gửi'),
        ListGroup(children: [
          item(LucideIcons.reply, Tone.group, 'Mã trả lời Hỏi giờ (MFR1.)',
              'Vài bit được/không cho các khung được hỏi, kèo bạn chọn và tên bạn nhập.'),
          item(LucideIcons.qrCode, Tone.group, 'Mã lịch tuần (MFW1.)',
              '210 ô bận/rảnh của một tuần, có thể làm mờ khối 1–2 giờ. Có hạn 7 ngày, thu hồi được.'),
          item(LucideIcons.vote, Tone.group, 'Mã mời (MFA1.) và xin dời (MFD1.)',
              'Các khung bạn hỏi, lựa chọn kèo, hạn dùng. Mã xin dời không kèm lý do.'),
        ]),
        const SectionHeader('Giới hạn để không ai suy ngược lịch'),
        ListGroup(children: [
          item(LucideIcons.listOrdered, Tone.suggest, 'Tối đa 5 khung mỗi lời hỏi', 'Hỏi ít khung để lộ ít thông tin.'),
          item(LucideIcons.calendarSync, Tone.suggest, 'Tối đa 3 lời hỏi mỗi nhóm mỗi ngày',
=======
          item(AppIcons.lock, Tone.neutral, 'Khung riêng tư', 'Luôn hiện là “bận” với nhóm, không có chữ nào khác.'),
        ]),
        const SectionHeader('Chỉ rời máy khi bạn gửi'),
        ListGroup(children: [
          item(AppIcons.reply, Tone.group, 'Câu trả lời lời hẹn',
              'Chỉ được/không cho từng khung giờ, lựa chọn bạn thích và tên bạn nhập.'),
          item(AppIcons.qrCode, Tone.group, 'Mã giờ rảnh tuần',
              '210 ô bận/rảnh của một tuần, có thể làm mờ khối 1–2 giờ. Có hạn 7 ngày, thu hồi được.'),
          item(AppIcons.vote, Tone.group, 'Mã mời (MFA1.) và xin dời (MFD1.)',
              'Các khung giờ bạn hỏi, các lựa chọn đi đâu, hạn dùng. Lời xin dời không kèm lý do.'),
        ]),
        const SectionHeader('Giới hạn để không ai suy ngược lịch'),
        ListGroup(children: [
          item(AppIcons.layers, Tone.suggest, 'Tối đa 5 khung mỗi lời hẹn', 'Hỏi ít khung để lộ ít thông tin.'),
          item(AppIcons.calendarSync, Tone.suggest, 'Tối đa 3 lời hẹn mỗi nhóm mỗi ngày',
>>>>>>> Stashed changes
              'Hỏi dồn nhiều lần có thể đoán ra lịch.'),
          item(AppIcons.eyeOff, Tone.suggest, 'Ẩn danh bắt buộc với cả lớp',
              'Nhóm trên 12 người hoặc nhóm cả lớp chỉ thấy số người mỗi khung.'),
          item(AppIcons.pencil, Tone.suggest, 'Trả lời khác đề xuất',
              'Bạn luôn đổi được “được” thành “không” mà không cần lý do.'),
        ]),
        const SectionHeader('Quyền xin'),
        ListGroup(children: [
          item(AppIcons.bell, Tone.neutral, 'Thông báo', 'Nhắc giờ học, thi, ca, đổi phòng.'),
          item(AppIcons.calendarRange, Tone.neutral, 'Lịch', 'Đọc giờ bận, ghi buổi bạn chọn.'),
          item(AppIcons.camera, Tone.neutral, 'Camera', 'Chỉ khi quét mã QR.'),
        ]),
        const SizedBox(height: 8),
        NoteBox.text(
          'Không xin: đọc toàn bộ thư viện ảnh (ảnh nhận qua Chia sẻ hoặc Photo Picker), đọc thông báo, vị trí, danh bạ.',
          icon: AppIcons.ban,
        ),
        const SizedBox(height: 8),
        NoteBox.text('Xoá toàn bộ dữ liệu bất cứ lúc nào trong Cài đặt → Dữ liệu.',
            icon: AppIcons.trash2, tone: Tone.alert),
      ]),
    );
  }
}
