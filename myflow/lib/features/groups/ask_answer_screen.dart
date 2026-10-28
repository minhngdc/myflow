import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/ui.dart';
import 'groups_screen.dart';

/// Trả lời lời hỏi (màn 14): máy tự đề xuất từ lịch trên máy (kể cả giờ bận đọc từ lịch điện thoại).
/// Lý do chỉ chủ máy thấy. Bạn đổi ý được, không cần giải thích. Chỉ vài bit được gửi đi.
class AskAnswerScreen extends ConsumerStatefulWidget {
  const AskAnswerScreen({super.key, required this.invite, this.from});
  final AskInvite invite;
  final String? from;

  @override
  ConsumerState<AskAnswerScreen> createState() => _AskAnswerScreenState();
}

class _AskAnswerScreenState extends ConsumerState<AskAnswerScreen> {
  List<bool>? _yes;
  List<String> _reasons = const [];
  late List<bool> _opt = List<bool>.filled(widget.invite.options.length, false);
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = await ref.read(appDataProvider.future);
    final slots = widget.invite.slots;
    if (slots.isEmpty) {
      if (mounted) setState(() => _yes = const []);
      return;
    }
    final from = slots.map((s) => s.start).reduce((a, b) => a.isBefore(b) ? a : b);
    final to = slots.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);
    final occ = data.occurrences(from.subtract(const Duration(hours: 1)), to);
    var phone = <TimeRange>[];
    if (data.deviceCalendarIds.isNotEmpty) {
      try {
        phone = await DeviceCalendarService().busy(data.deviceCalendarIds, from, to);
      } catch (_) {}
    }
    final reasons = <String>[];
    final yes = <bool>[];
    for (final s in slots) {
      Occurrence? hit;
      for (final o in occ) {
        if (o.range.overlaps(s)) {
          hit = o;
          break;
        }
      }
      final phoneHit = phone.any((b) => b.overlaps(s));
      if (hit != null) {
        reasons.add(hit.event.isPrivate
            ? 'Trùng khung riêng tư ${hm(hit.start)}–${hm(hit.end)}'
            : 'Trùng ${hit.event.title} ${hm(hit.start)}–${hm(hit.end)}');
        yes.add(false);
      } else if (phoneHit) {
        reasons.add('Bận theo lịch điện thoại (chỉ đọc giờ)');
        yes.add(false);
      } else {
        reasons.add('Rảnh theo lịch trên máy');
        yes.add(true);
      }
    }
    if (!mounted) return;
    setState(() {
      _yes = yes;
      _reasons = reasons;
      _name.text = data.myName;
    });
  }

  Future<void> _send() async {
    final invite = widget.invite;
    final yes = _yes!;
    final name = _name.text.trim().isEmpty ? 'Thành viên' : _name.text.trim();
    final code = AskProtocol.encodeReply(AskReply(askId: invite.id, name: name, slotYes: yes, optionYes: _opt));
    await removeFromInbox(ref, invite.id);
    if (!mounted) return;
    final bits = yes.map((b) => b ? 'Được' : 'Không').join(' · ');
    await showCodeShareSheet(
      context,
      title: 'Gửi câu trả lời',
      subtitle: '${widget.from ?? 'Người hỏi'} sẽ thấy: $name — $bits',
      code: code,
      message: 'Trả lời “${invite.title}”: $bits\n$code',
      note:
          'Mã chỉ chứa ${yes.length} bit được/không${_opt.isEmpty ? '' : ' và kèo bạn chọn'}. Lịch của bạn không rời máy.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final yes = _yes;
    final invite = widget.invite;
    final expired = invite.expires.isBefore(DateTime.now());
    final who = (widget.from == null || widget.from!.isEmpty) ? 'Bạn cùng nhóm' : widget.from!;
    final isSwap = invite.kind == 'swap';
    final p = context.flow;
    final left = invite.expires.difference(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: Text(isSwap ? 'Trả lời nhờ đổi ca' : 'Trả lời Hỏi giờ')),
      body: yes == null
          ? const LoadingView()
          : FlowList(bottom: 32, children: [
              FlowCard(
                tone: isSwap ? Tone.shift : Tone.group,
                child: Row(children: [
                  LetterAvatar(who, tone: isSwap ? Tone.shift : Tone.group),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(isSwap ? '$who nhờ thay ca: ${invite.title}' : '$who hỏi: ${invite.title}',
                          style: context.text.titleMedium),
                      Muted(expired ? 'Mã đã hết hạn' : 'Mã hết hạn sau ${spanText(left.inMinutes)}', size: 12),
                    ]),
                  ),
                ]),
              ),
              if (expired)
<<<<<<< Updated upstream
                NoteBox.text('Lời hỏi đã hết hạn. Nhờ $who tạo lại mã mới.',
                    icon: LucideIcons.timerOff, tone: Tone.alert),
              SectionHeader(isSwap ? 'Máy bạn xét' : 'Máy bạn đề xuất'),
=======
                NoteBox.text('Lời hẹn đã hết hạn. Nhờ $who gửi lại lời hẹn mới.',
                    icon: AppIcons.timerOff, tone: Tone.alert),
              SectionHeader(isSwap ? 'App xét theo lịch của bạn' : 'App đề xuất theo lịch của bạn'),
>>>>>>> Stashed changes
              for (var i = 0; i < invite.slots.length; i++)
                FlowCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  radius: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                            '${invite.slots.length > 1 ? 'K${i + 1} · ' : ''}${weekdayName(invite.slots[i].start).replaceFirst('Thứ ', 'T')} '
                            '${dm(invite.slots[i].start)} · ${hm(invite.slots[i].start)}–${hm(invite.slots[i].end)}',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                      ),
                      SizedBox(
                        width: 156,
                        child: FlowSegmented<bool>(
                          values: const [true, false],
                          labels: [isSwap ? 'Nhận' : 'Được', 'Không'],
                          selected: yes[i],
                          onChanged: (v) => setState(() => yes[i] = v),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(AppIcons.lock, size: 14, color: p.ink3),
                      const SizedBox(width: 4),
                      Expanded(child: Muted('Chỉ bạn thấy: ${i < _reasons.length ? _reasons[i] : ''}', size: 12)),
                    ]),
                  ]),
                ),
              if (invite.options.isNotEmpty) ...[
                const SectionHeader('Kèo bạn thích'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var i = 0; i < invite.options.length; i++)
                    PillButton(
                      label: invite.options[i],
                      icon: _opt[i] ? AppIcons.check : AppIcons.mapPin,
                      selected: _opt[i],
                      onTap: () => setState(() => _opt = List<bool>.from(_opt)..[i] = !_opt[i]),
                    ),
                ]),
              ],
              SectionHeader('$who sẽ thấy'),
              FlowCard(
                child: Row(children: [
                  LetterAvatar(_name.text.isEmpty ? '?' : _name.text, size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _name,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(isDense: true, labelText: 'Tên hiện khi trả lời'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(yes.map((b) => b ? (isSwap ? 'Nhận' : 'Được') : 'Không').join(' · '),
                        textAlign: TextAlign.right, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
                  ),
                ]),
              ),
              const Muted('Bạn có thể trả lời khác với đề xuất mà không cần lý do.', size: 12),
              const SizedBox(height: 12),
              ToneButton(
                label: 'Gửi câu trả lời',
                icon: AppIcons.send,
                tone: Tone.group,
                expand: true,
                onPressed: expired ? null : _send,
              ),
            ]),
    );
  }
}
