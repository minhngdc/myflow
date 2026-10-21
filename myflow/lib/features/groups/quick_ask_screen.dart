import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/ui.dart';
import 'swap_screen.dart';
import 'ask_create_screen.dart';
import 'ask_result_screen.dart';
import 'groups_screen.dart';

class _Tpl {
  const _Tpl(this.question, this.icon, this.slot);
  final String question;
  final IconData icon;
  final TimeRange Function(DateTime now) slot;
}

DateTime _at(DateTime d, int h, [int m = 0]) => DateTime(d.year, d.month, d.day, h, m);

final _templates = <_Tpl>[
  _Tpl('Ai rảnh tối nay?', LucideIcons.moon, (now) {
    final day = now.hour >= 21 ? addDays(dateOnly(now), 1) : dateOnly(now);
    return TimeRange(_at(day, 19), _at(day, 22));
  }),
  _Tpl('Ăn trưa mai?', LucideIcons.utensils, (now) {
    final d = addDays(dateOnly(now), 1);
    return TimeRange(_at(d, 11, 30), _at(d, 13));
  }),
  _Tpl('Đá bóng thứ 7?', LucideIcons.trophy, (now) {
    var d = dateOnly(now);
    while (d.weekday != DateTime.saturday || !_at(d, 17).isAfter(now)) {
      d = addDays(d, 1);
    }
    return TimeRange(_at(d, 17), _at(d, 19));
  }),
  _Tpl('Cà phê sáng mai?', LucideIcons.coffee, (now) {
    final d = addDays(dateOnly(now), 1);
    return TimeRange(_at(d, 7, 30), _at(d, 8, 30));
  }),
];

/// Hỏi nhanh (H5): một câu, một khung giờ, đếm ngay; có thể kèm tối đa 3 lựa chọn kèo. Máy từng người tự trả lời
/// từ lịch, kể cả bạn đã đi làm chỉ có Google Calendar hay Outlook trên điện thoại. Kết quả mặc định ẩn danh.
class QuickAskScreen extends ConsumerStatefulWidget {
  const QuickAskScreen({super.key, this.teamId});
  final String? teamId;

  @override
  ConsumerState<QuickAskScreen> createState() => _QuickAskScreenState();
}

class _QuickAskScreenState extends ConsumerState<QuickAskScreen> {
  String? _teamId;
  int _tpl = 0;
  String? _askId;
  bool _anonymous = true;
  final List<String> _options = [];
  final TextEditingController _option = TextEditingController();

  @override
  void dispose() {
    _option.dispose();
    super.dispose();
  }

  void _addOption() {
    final v = _option.text.trim();
    if (v.isEmpty || _options.length >= 3 || _options.contains(v)) return;
    setState(() {
      _options.add(v);
      _option.clear();
    });
  }

  @override
  void initState() {
    super.initState();
    _teamId = widget.teamId;
  }

  Future<void> _send(Team team) async {
    final repo = await ref.read(repoProvider.future);
    if (await repo.asksCreatedOn(team.id, DateTime.now()) >= 3) {
      if (mounted) showFlowSnack(context, 'Mỗi nhóm chỉ được hỏi tối đa 3 lần trong một ngày.');
      return;
    }
    final t = _templates[_tpl];
    final slot = t.slot(DateTime.now());
    final invite = AskInvite(
      id: newId(),
      title: t.question,
      kind: 'quick',
      slots: [slot],
      options: List.of(_options),
      anonymous: _anonymous || team.forceAnonymous,
      expires: slot.start.isAfter(DateTime.now()) ? slot.start : DateTime.now().add(const Duration(hours: 6)),
    );
    final code = AskProtocol.encodeInvite(invite);
    await repo.insertAsk(AskRecord(id: invite.id, teamId: team.id, code: code, createdAt: DateTime.now()));
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    setState(() => _askId = invite.id);
    await showCodeShareSheet(
      context,
      title: 'Hỏi “${t.question}”',
      subtitle: '${team.name} · ${weekdayName(slot.start)} ${hm(slot.start)}–${hm(slot.end)}',
      code: code,
      message: '${t.question} (${weekdayName(slot.start)} ${hm(slot.start)}–${hm(slot.end)})'
          '${_options.isEmpty ? '' : '. Kèo: ${_options.join(' / ')}'}. '
          'Có MyFlow thì quét mã, máy tự trả lời. Chưa có thì nhắn “được” nhé!\n$code',
      note: 'Bạn chưa cài app vẫn trả lời tay trong Zalo; bạn tick giúp ở màn kết quả.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi nhanh')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (data.teams.isEmpty) {
            return EmptyState(
              icon: LucideIcons.users,
              title: 'Chưa có nhóm',
              actions: [ToneButton(label: 'Tạo nhóm', onPressed: () => createTeamDialog(context, ref))],
            );
          }
          final team = data.team(_teamId ?? '') ??
              data.teams.firstWhere((t) => t.name.contains('bạn'), orElse: () => data.teams.first);
          final withCode = team.members.where((m) => m.availabilityCode != null).length;
          final now = DateTime.now();
          final askId = _askId;
          final replies = askId == null
              ? const <ReplyRecord>[]
              : (ref.watch(repliesProvider(askId)).value ?? const <ReplyRecord>[]);
          final decoded = replies.map((r) => AskProtocol.decodeReply(r.code)).whereType<AskReply>().toList();
          final yes = decoded.where((r) => r.slotYes.isNotEmpty && r.slotYes.first).length;
          final t = _templates[_tpl];
          final slot = t.slot(now);
          final p = context.flow;
          return FlowList(bottom: 32, children: [
            DropdownButtonFormField<String>(
              initialValue: team.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hỏi nhóm'),
              items: [for (final x in data.teams) DropdownMenuItem(value: x.id, child: Text(x.name))],
              onChanged: (v) => setState(() {
                _teamId = v;
                _askId = null;
              }),
            ),
            const SizedBox(height: 6),
            Muted(
                '${team.members.length + 1} người · $withCode đã chia sẻ giờ rảnh · ${team.members.length - withCode} sẽ trả lời tay',
                size: 12),
            const SectionHeader('Mẫu câu'),
            for (var i = 0; i < _templates.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: i == _tpl ? p.soft(Tone.klass) : p.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: i == _tpl ? p.base(Tone.klass) : p.line, width: i == _tpl ? 2 : 1),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() {
                      _tpl = i;
                      _askId = null;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        LeadIcon(_templates[i].icon, tone: i == _tpl ? Tone.klass : Tone.neutral),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_templates[i].question, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Muted(() {
                              final s = _templates[i].slot(now);
                              return '${sameDay(s.start, now) ? 'Hôm nay' : weekdayName(s.start)} ${hm(s.start)}–${hm(s.end)}';
                            }(), size: 12),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            SectionHeader('Kèo (tuỳ chọn, tối đa 3)', count: _options.isEmpty ? null : _options.length),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in _options)
                InputChip(
                  avatar: const Icon(LucideIcons.mapPin, size: 16),
                  label: Text(o),
                  onDeleted: askId != null ? null : () => setState(() => _options.remove(o)),
                ),
            ]),
            if (_options.length < 3 && askId == null) ...[
              const SizedBox(height: 6),
              TextField(
                controller: _option,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _addOption(),
                decoration: InputDecoration(
                  hintText: 'Ví dụ: Lẩu Thái, Cà phê gần trường',
                  suffixIcon: IconButton(
                      tooltip: 'Thêm kèo', icon: const Icon(LucideIcons.plus), onPressed: _addOption),
                ),
              ),
            ],
            const SizedBox(height: 12),
            FlowCard(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ẩn danh', style: TextStyle(fontWeight: FontWeight.w600)),
                    Muted('Chỉ đếm số người rảnh', size: 12),
                  ]),
                ),
                Switch(
                    value: _anonymous || team.forceAnonymous,
                    onChanged: team.forceAnonymous ? null : (v) => setState(() => _anonymous = v)),
              ]),
            ),
            if (askId != null) ...[
              FlowCard(
                tone: Tone.group,
                child: Column(children: [
                  Muted('${t.question} · ${hm(slot.start)}–${hm(slot.end)}', size: 12),
                  Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '$yes',
                        style: TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: p.strong(Tone.group))),
                    TextSpan(text: '/${team.members.length}', style: TextStyle(fontSize: 20, color: p.ink2)),
                  ])),
                  Text(
                      'người rảnh · ${decoded.length - yes} bận · ${team.members.length - decoded.length} chưa trả lời',
                      style: const TextStyle(fontSize: 13)),
                ]),
              ),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => pushScreen(context, AskResultScreen(askId: askId)),
                    child: const Text('Xem kết quả'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ToneButton(
                    label: 'Hỏi giờ chính thức',
                    icon: LucideIcons.vote,
                    tone: Tone.group,
                    onPressed: () => pushScreen(context,
                        AskCreateScreen(teamId: team.id, prefill: slot, title: t.question.replaceAll('?', ''))),
                  ),
                ),
              ]),
            ] else
              ToneButton(
                  label: 'Hỏi “${t.question}”', icon: LucideIcons.send, expand: true, onPressed: () => _send(team)),
            const SizedBox(height: 12),
            ListGroup(children: [
              ListRow(
                lead: const LeadIcon(LucideIcons.arrowLeftRight, tone: Tone.shift),
                title: 'Nhờ thay hoặc dời một buổi',
                subtitle: 'Ca làm, buổi trực: máy mỗi người tự xét ai nhận được',
                chevron: true,
                onTap: () => pushScreen(context, SwapScreen(teamId: team.id)),
              ),
            ]),
          ]);
        },
      ),
    );
  }
}
