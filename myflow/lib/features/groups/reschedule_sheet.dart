import 'package:flutter/material.dart';

import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/models.dart';
import '../widgets/code_share_sheet.dart';

/// C8: buổi hẹn bị lịch mới đè → gửi mã "xin dời" (vài byte), không gửi lý do.
Future<void> showRescheduleSheet(BuildContext context, Occurrence meeting, String myName) {
  final code = AskProtocol.encodeReschedule(
    RescheduleRequest(title: meeting.event.title, start: meeting.start, name: myName),
  );
  final when = '${weekdayName(meeting.start)} ${dm(meeting.start)}';
  return showCodeShareSheet(
    context,
    title: 'Xin dời “${meeting.event.title}”',
    subtitle: 'Người hẹn sẽ chỉ thấy: “$myName xin dời buổi $when”.',
    code: code,
    message: '$myName xin dời buổi “${meeting.event.title}” $when, ${hm(meeting.start)}. Mở MyFlow → Quét mã:\n$code',
    note: 'Mã không chứa lý do hay lịch của bạn. Người nhận có thể hẹn lại giờ mới ngay từ mã này.',
  );
}
