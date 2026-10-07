import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../state/busy.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';

/// Trả lời lời hỏi (màn 14): máy tự đề xuất từ lịch trên máy, bạn đổi ý được. Chỉ câu trả lời được gửi đi.
class AskAnswerScreen extends ConsumerStatefulWidget {
  const AskAnswerScreen({super.key, required this.invite});
  final AskInvite invite;

  @override
  ConsumerState<AskAnswerScreen> createState() => _AskAnswerScreenState();
}

class _AskAnswerScreenState extends ConsumerState<AskAnswerScreen> {
  List<bool>? _yes;
  late List<bool> _opt = List<bool>.filled(widget.invite.options.length, false);
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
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
    final busy = await myBusy(data, from, to);
    if (!mounted) return;
    setState(() {
      _yes = AskProtocol.autoAnswer(widget.invite, busy);
      _name.text = data.myName;
    });
  }

  @override
  Widget build(BuildContext context) {
    final yes = _yes;
    final invite = widget.invite;
    final expired = invite.expires.isBefore(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Trả lời Hỏi giờ')),
      body: yes == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(invite.title, style: Theme.of(context).textTheme.titleLarge),
                if (invite.kind == 'swap') const Text('Lời nhờ đổi ca: chọn "được" nếu bạn nhận được ca này.'),
                if (expired) const Text('Lời hỏi đã hết hạn.'),
                const SizedBox(height: 8),
                const Text('Máy bạn đã tự so với lịch trên máy. Bạn có thể đổi thành "không" mà không cần lý do.'),
                for (var i = 0; i < invite.slots.length; i++)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: yes[i],
                    onChanged: (v) => setState(() => yes[i] = v),
                    title: Text('${weekdayName(invite.slots[i].start)} ${dm(invite.slots[i].start)} · '
                        '${hm(invite.slots[i].start)}–${hm(invite.slots[i].end)}'),
                    subtitle: Text(yes[i] ? 'Được' : 'Không'),
                  ),
                if (invite.options.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Bạn muốn kèo nào?'),
                  for (var i = 0; i < invite.options.length; i++)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _opt[i],
                      title: Text(invite.options[i]),
                      onChanged: (v) => setState(() {
                        _opt = List<bool>.from(_opt)..[i] = v ?? false;
                      }),
                    ),
                ],
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'Tên của bạn')),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: expired
                      ? null
                      : () {
                          final code = AskProtocol.encodeReply(AskReply(
                            askId: invite.id,
                            name: _name.text.trim().isEmpty ? 'Thành viên' : _name.text.trim(),
                            slotYes: yes,
                            optionYes: _opt,
                          ));
                          showCodeShareSheet(
                            context,
                            title: 'Gửi câu trả lời cho trưởng nhóm',
                            code: code,
                            message: 'Trả lời "${invite.title}":\n$code',
                          );
                        },
                  child: const Text('Tạo mã trả lời'),
                ),
              ],
            ),
    );
  }
}
