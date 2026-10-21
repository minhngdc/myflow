import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../../services/outbound_share.dart';
import '../widgets/ui.dart';

/// Ba mẫu câu nhắn nhanh trong buổi hẹn (H7).
const List<String> quickMessages = ['Mình đến trễ 10 phút', 'Mình đến rồi', 'Dời 30 phút được không?'];

/// Nhắn nhanh trong buổi hẹn đã chốt (H7): chạm một mẫu câu, app mở bảng Chia sẻ để gửi sang Zalo.
/// Không có chat trong app: MyFlow không gửi, không lưu và không đọc lại tin.
class QuickMessageCard extends StatelessWidget {
  const QuickMessageCard({super.key, required this.meeting, this.margin = const EdgeInsets.only(bottom: 12)});
  final Occurrence meeting;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final now = DateTime.now();
    return FlowCard(
      margin: margin,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('Nhắn nhanh · ${meeting.event.title} ${whenInline(meeting.start, now)}',
            icon: LucideIcons.messageCircle, tone: Tone.group),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in quickMessages)
            ActionChip(
              avatar: Icon(LucideIcons.send, size: 15, color: p.strong(Tone.group)),
              label: Text(m),
              onPressed: () async {
                final ok = await OutboundShare.text('$m (${meeting.event.title}, ${hm(meeting.start)})');
                if (!ok && context.mounted) showFlowSnack(context, 'Đã chép tin. Dán vào Zalo để gửi.');
              },
            ),
        ]),
        const SizedBox(height: 8),
        const Muted('Mở Zalo với tin đã soạn. MyFlow không lưu hay chuyển tin nhắn.', size: 12.5),
      ]),
    );
  }
}
