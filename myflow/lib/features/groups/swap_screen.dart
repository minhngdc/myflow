import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/ui.dart';
import 'ask_answer_screen.dart';
import 'groups_screen.dart';

/// Nhờ đổi ca hoặc trực thay (C9). Máy mỗi đồng nghiệp tự xét ca đó có chạm lịch bận của họ không.
/// Người nhờ chỉ thấy ai đồng ý; không ai phải gửi bảng ca. App chỉ tìm người thay, đổi ca chính thức theo quy định chỗ làm.
class SwapScreen extends ConsumerStatefulWidget {
  const SwapScreen(
      {super.key, this.shiftEventId, this.shiftStart, this.slotStart, this.slotEnd, this.slotTitle, this.teamId});
  final String? shiftEventId;
  final DateTime? shiftStart;
  final DateTime? slotStart;
  final DateTime? slotEnd;
  final String? slotTitle;
  final String? teamId;

  @override
  ConsumerState<SwapScreen> createState() => _SwapScreenState();
}

class _Shift {
  const _Shift(this.title, this.start, this.end, this.place);
  final String title;
  final DateTime start;
  final DateTime end;
  final String? place;
  TimeRange get range => TimeRange(start, end);
}

class _SwapScreenState extends ConsumerState<SwapScreen> {
  _Shift? _picked;
  String? _teamId;
  _Shift? _exchange;
  final _role = TextEditingController();
  String? _askId;

  @override
  void initState() {
    super.initState();
    _teamId = widget.teamId;
    if (widget.slotStart != null && widget.slotEnd != null) {
      _picked = _Shift(widget.slotTitle ?? 'Ca làm', widget.slotStart!, widget.slotEnd!, null);
    }
  }

  @override
  void dispose() {
    _role.dispose();
    super.dispose();
  }

  List<_Shift> _shifts(AppData data) {
    final now = DateTime.now();
    return [
      for (final o in data.occurrences(now, addDays(dateOnly(now), 21)))
        if (o.event.kind == EventKind.shift) _Shift(o.event.title, o.start, o.end, o.location),
    ];
  }

  Occurrence? _clash(AppData data, _Shift s) {
    for (final o in data.occurrences(s.start.subtract(const Duration(hours: 1)), s.end)) {
      if (o.event.kind == EventKind.shift) continue;
      if (o.range.overlaps(s.range)) return o;
    }
    return null;
  }

  String _label(_Shift s) =>
      '${weekdayName(s.start).replaceFirst('Thứ ', 'T')} ${dm(s.start)} · ${s.title} ${hm(s.start)}–${hm(s.end)}';

  Future<void> _send(AppData data, Team team, _Shift s) async {
    final repo = await ref.read(repoProvider.future);
    final role = _role.text.trim();
    final invite = AskInvite(
      id: newId(),
      title: '${s.title}${role.isEmpty ? '' : ' · $role'}',
      kind: 'swap',
      slots: [s.range],
      options: _exchange == null ? const [] : ['Đổi lại: ${_label(_exchange!)}'],
      expires: s.start.isAfter(DateTime.now()) ? s.start : DateTime.now().add(const Duration(hours: 12)),
    );
    final code = AskProtocol.encodeInvite(invite);
    await repo.insertAsk(AskRecord(id: invite.id, teamId: team.id, code: code, createdAt: DateTime.now()));
    await repo.insertSwapRequest(
        id: newId(), teamId: team.id, title: invite.title, start: s.start, end: s.end, askId: invite.id);
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    setState(() => _askId = invite.id);
    await showCodeShareSheet(
      context,
      title: 'Gửi nhờ đổi ca',
      subtitle: '${team.name} · ${_label(s)}',
      code: code,
      message: 'Mình cần người thay ${_label(s)}${role.isEmpty ? '' : ' ($role)'}. Ai nhận được thì quét mã MyFlow, '
          'máy tự xét giúp. Cảm ơn mọi người!\n$code',
      note: 'Mã không chứa lý do bạn cần đổi. Đồng nghiệp chỉ trả lời nhận được hay không.',
    );
  }

  Future<void> _sample(Team team, String askId, _Shift s) async {
    final repo = await ref.read(repoProvider.future);
    for (final m in team.members) {
      final c = m.availabilityCode;
      final w = c == null ? null : AvailabilityCodec.decode(c);
      if (w == null) continue;
      final weeks = (dateOnly(s.start).difference(w.weekStart).inDays / 7).floor();
      final shifted = TimeRange(addDays(s.start, -7 * weeks), addDays(s.end, -7 * weeks));
      final reply = AskReply(askId: askId, name: m.name, slotYes: [w.isFree(shifted)]);
      await repo.upsertReply(ReplyRecord(
          id: newId(), askId: askId, name: m.name, code: AskProtocol.encodeReply(reply), receivedAt: DateTime.now()));
    }
    ref.invalidate(repliesProvider(askId));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Nhờ đổi ca')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final shifts = _shifts(data)
            ..sort((a, b) {
              final ca = _clash(data, a) != null ? 0 : 1;
              final cb = _clash(data, b) != null ? 0 : 1;
              return ca != cb ? ca.compareTo(cb) : a.start.compareTo(b.start);
            });
          if (_picked == null && widget.shiftStart != null) {
            for (final s in shifts) {
              if (s.start == widget.shiftStart) _picked = s;
            }
          }
          final picked = _picked ?? (shifts.isEmpty ? null : shifts.first);
          final teams = [...data.teams]..sort((a, b) => (a.kind == 'work' ? 0 : 1).compareTo(b.kind == 'work' ? 0 : 1));
          final team = data.team(_teamId ?? '') ?? (teams.isEmpty ? null : teams.first);
          final inbox = data.inboxInvites
              .map(AskProtocol.decodeInvite)
              .whereType<AskInvite>()
              .where((i) => i.kind == 'swap')
              .toList();
          if (picked == null) {
            return FlowList(children: [
              const EmptyState(
                icon: LucideIcons.coffee,
                tone: Tone.shift,
                title: 'Chưa có ca nào sắp tới',
                message: 'Thêm ảnh bảng ca rồi chạm vào tên bạn để lấy các ca của mình.',
              ),
              ..._incoming(context, data, inbox),
            ]);
          }
          final clash = _clash(data, picked);
          final askId = _askId;
          final replies = askId == null
              ? const <ReplyRecord>[]
              : (ref.watch(repliesProvider(askId)).value ?? const <ReplyRecord>[]);
          final decoded = replies.map((r) => AskProtocol.decodeReply(r.code)).whereType<AskReply>().toList();
          final yes = decoded.where((r) => r.slotYes.isNotEmpty && r.slotYes.first).toList();
          return FlowList(bottom: 32, children: [
            FlowCard(
              tone: clash != null ? Tone.alert : Tone.shift,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Eyebrow('Ca cần người thay',
                    icon: clash != null ? LucideIcons.triangleAlert : LucideIcons.arrowLeftRight,
                    tone: clash != null ? Tone.alert : Tone.shift),
                const SizedBox(height: 6),
                Text(
                    '${weekdayName(picked.start)} ${dm(picked.start)} · ${picked.title} ${hm(picked.start)}–${hm(picked.end)}',
                    style: context.text.titleMedium),
                Muted(clash != null
                    ? 'Trùng ${clash.event.title} ${hm(clash.start)}. Lý do này không được gửi đi.'
                    : 'Không cần lý do. Đồng nghiệp chỉ thấy ca cần thay.'),
              ]),
            ),
            if (shifts.length > 1 && askId == null) ...[
              const SectionHeader('Chọn ca khác'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final s in shifts.take(8)) ...[
                    PillButton(
                      label: _label(s),
                      icon: _clash(data, s) != null ? LucideIcons.triangleAlert : null,
                      selected: s.start == picked.start,
                      onTap: () => setState(() => _picked = s),
                    ),
                    const SizedBox(width: 6),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 12),
            if (team != null)
              DropdownButtonFormField<String>(
                initialValue: team.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Gửi tới'),
                items: [
                  for (final t in teams)
                    DropdownMenuItem(value: t.id, child: Text('${t.name} · ${t.members.length} người'))
                ],
                onChanged: askId != null ? null : (v) => setState(() => _teamId = v),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _role,
              enabled: askId == null,
              decoration: const InputDecoration(labelText: 'Vị trí (tuỳ chọn)', hintText: 'Ví dụ: Pha chế'),
            ),
            const SectionHeader('Đổi lại (tuỳ chọn)'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              PillButton(
                  label: 'Không cần đổi lại',
                  selected: _exchange == null,
                  onTap: () => setState(() => _exchange = null)),
              for (final s in shifts.where((s) => s.start != picked.start).take(3))
                PillButton(
                    label: _label(s),
                    selected: _exchange?.start == s.start,
                    onTap: () => setState(() => _exchange = s)),
            ]),
            const SizedBox(height: 14),
            if (askId == null)
              ToneButton(
                label: team == null ? 'Tạo nhóm chỗ làm trước' : 'Gửi nhờ đổi ca tới ${team.name}',
                icon: LucideIcons.send,
                tone: Tone.alert,
                expand: true,
                onPressed: team == null ? () => createTeamDialog(context, ref) : () => _send(data, team, picked),
              )
            else ...[
              SectionHeader('Phản hồi · ${decoded.length}/${team?.members.length ?? 0} máy đã xét'),
              ListGroup(children: [
                for (final r in yes)
                  ListRow(
                    lead: LetterAvatar(r.name, tone: Tone.group),
                    title: r.name,
                    subtitle: 'Có thể nhận${r.optionYes.isNotEmpty && r.optionYes.first ? ' · muốn đổi lại' : ''}',
                    trailing: ToneButton(
                      label: 'Chọn',
                      tone: Tone.group,
                      small: true,
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: 'Cảm ơn ${r.name} đã nhận thay ${_label(picked)}!'));
                        if (context.mounted) {
                          showFlowSnack(context, 'Đã báo ${r.name}. Nhớ báo quản lý theo quy định chỗ làm.');
                        }
                      },
                    ),
                  ),
                if (decoded.length - yes.length > 0)
                  ListRow(
                    lead: LeadIcon(null,
                        child: Text('+${decoded.length - yes.length}',
                            style: const TextStyle(fontWeight: FontWeight.w700))),
                    title: '${decoded.length - yes.length} người không nhận được',
                    subtitle: 'Không hiện lý do',
                  ),
                if (decoded.isEmpty)
                  const ListRow(
                      title: 'Chưa có ai trả lời', subtitle: 'Quét hoặc dán mã trả lời khi đồng nghiệp gửi lại'),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: () => scanAndHandle(context, ref),
                    icon: const Icon(LucideIcons.scanLine),
                    label: const Text('Quét trả lời')),
                if (team != null)
                  TextButton.icon(
                    onPressed: () => _sample(team, askId, picked),
                    icon: const Icon(LucideIcons.flaskConical),
                    label: const Text('Đồng nghiệp mẫu trả lời'),
                  ),
              ]),
            ],
            NoteBox.text('App chỉ giúp tìm người thay. Đổi ca chính thức vẫn theo quy định của chỗ làm.',
                icon: LucideIcons.gavel, margin: const EdgeInsets.only(top: 12)),
            ..._incoming(context, data, inbox),
          ]);
        },
      ),
    );
  }

  List<Widget> _incoming(BuildContext context, AppData data, List<AskInvite> inbox) {
    if (inbox.isEmpty) return const [];
    return [
      const SectionHeader('Gửi tới bạn'),
      for (final i in inbox)
        FlowCard(
          onTap: () => pushScreen(context, AskAnswerScreen(invite: i, from: data.settings['inbox_from'])),
          child: Row(children: [
            LetterAvatar(data.settings['inbox_from'] ?? '?', tone: Tone.suggest),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Nhờ thay ca: ${i.title}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Muted(
                    '${weekdayName(i.slots.first.start)} ${dm(i.slots.first.start)} · ${hm(i.slots.first.start)}–${hm(i.slots.first.end)}',
                    size: 12),
              ]),
            ),
            const Icon(LucideIcons.chevronRight),
          ]),
        ),
    ];
  }
}
