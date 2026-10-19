import 'package:flutter/material.dart';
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
import 'ask_result_screen.dart';
import 'groups_screen.dart';
import 'team_detail_screen.dart';

/// Tạo lời hỏi (C1): trưởng nhóm không xin lịch của ai. Tối đa 5 khung, tối đa 3 lựa chọn kèo,
/// ẩn danh tuỳ chọn (bắt buộc với cả lớp, C6). Tối đa 3 lần hỏi mỗi nhóm mỗi ngày.
class AskCreateScreen extends ConsumerStatefulWidget {
  const AskCreateScreen({super.key, this.teamId, this.prefill, this.title, this.kind = 'meet'});
  final String? teamId;
  final TimeRange? prefill;
  final String? title;
  final String kind;

  @override
  ConsumerState<AskCreateScreen> createState() => _AskCreateScreenState();
}

class _AskCreateScreenState extends ConsumerState<AskCreateScreen> {
  late final TextEditingController _title = TextEditingController(text: widget.title ?? 'Họp nhóm');
  final _option = TextEditingController();
  final List<TimeRange> _slots = [];
  final List<String> _options = [];
  int _minutes = 90;
  bool _anonymous = false;
  String? _teamId;
  int _todayCount = 0;

  @override
  void initState() {
    super.initState();
    _teamId = widget.teamId;
    final p = widget.prefill;
    if (p != null) {
      _slots.add(p);
      _minutes = p.duration.inMinutes;
    }
    _loadCount();
  }

  @override
  void dispose() {
    _title.dispose();
    _option.dispose();
    super.dispose();
  }

  Future<void> _loadCount() async {
    final id = _teamId;
    if (id == null) return;
    final repo = await ref.read(repoProvider.future);
    final n = await repo.asksCreatedOn(id, DateTime.now());
    if (mounted) setState(() => _todayCount = n);
  }

  void _suggest(AppData data, Team team) {
    final monday = startOfWeek(DateTime.now());
    final (heat, _) = teamHeat(data, team, monday);
    var s = AvailabilityCodec.suggest(heat, monday,
        lenSlots: (_minutes / WeekAvailability.step).ceil(), count: 3, after: DateTime.now());
    if (s.isEmpty) {
      final next = addDays(monday, 7);
      s = AvailabilityCodec.suggest(heat, next, lenSlots: (_minutes / WeekAvailability.step).ceil(), count: 3);
    }
    setState(() {
      for (final r in s) {
        if (_slots.length < AskProtocol.maxSlots && !_slots.any((x) => x.overlaps(r))) _slots.add(r);
      }
      _slots.sort((a, b) => a.start.compareTo(b.start));
    });
    if (s.isEmpty) showFlowSnack(context, 'Chưa đủ mã lịch để gợi ý. Thêm khung bằng tay.');
  }

  Future<void> _addSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: dateOnly(now),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 19, minute: 30));
    if (time == null) return;
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (_slots.length < AskProtocol.maxSlots) _slots.add(TimeRange(start, start.add(Duration(minutes: _minutes))));
      _slots.sort((a, b) => a.start.compareTo(b.start));
    });
  }

  Future<void> _create(Team team) async {
    if (_slots.isEmpty) {
      showFlowSnack(context, 'Thêm ít nhất một khung giờ');
      return;
    }
    final repo = await ref.read(repoProvider.future);
    final createdToday = await repo.asksCreatedOn(team.id, DateTime.now());
    if (createdToday >= 3) {
      if (mounted) {
        showFlowSnack(context, 'Mỗi nhóm chỉ được tạo tối đa 3 lời hỏi trong một ngày (giới hạn suy ngược lịch).');
      }
      return;
    }
    final invite = AskInvite(
      id: newId(),
      title: _title.text.trim().isEmpty ? 'Hẹn nhóm' : _title.text.trim(),
      kind: widget.kind,
      slots: _slots,
      options: _options.take(AskProtocol.maxOptions).toList(),
      anonymous: _anonymous || team.forceAnonymous,
      expires: DateTime.now().add(const Duration(hours: 24)),
    );
    final code = AskProtocol.encodeInvite(invite);
    await repo.insertAsk(AskRecord(id: invite.id, teamId: team.id, code: code, createdAt: DateTime.now()));
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final slotsText = [
      for (var i = 0; i < invite.slots.length; i++)
        'K${i + 1}: ${weekdayName(invite.slots[i].start)} ${dm(invite.slots[i].start)} ${hm(invite.slots[i].start)}–${hm(invite.slots[i].end)}'
    ].join('\n');
    await showCodeShareSheet(
      context,
      title: 'Mã mời đã tạo',
      subtitle: '${team.name} · ${invite.slots.length} khung · hết hạn sau 24 giờ',
      code: code,
      message:
          '${invite.title}: bạn rảnh khung nào?\n$slotsText\nMở MyFlow → Quét mã (hoặc chép cả tin này rồi Dán mã):\n$code',
      note: 'Mã chỉ chứa các khung được hỏi và lựa chọn kèo. Máy từng bạn tự trả lời, không ai thấy lịch của ai.',
      secondaryLabel: 'Xem kết quả',
      onSecondary: () => nav.pushReplacement(MaterialPageRoute(builder: (_) => AskResultScreen(askId: invite.id))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi giờ')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (data.teams.isEmpty) {
            return EmptyState(
              icon: LucideIcons.users,
              title: 'Chưa có nhóm',
              message: 'Tạo nhóm trước để gửi lời Hỏi giờ.',
              actions: [ToneButton(label: 'Tạo nhóm', onPressed: () => createTeamDialog(context, ref))],
            );
          }
          final team = data.team(_teamId ?? '') ?? data.teams.first;
          if (_teamId != team.id) {
            _teamId = team.id;
            WidgetsBinding.instance.addPostFrameCallback((_) => _loadCount());
          }
          final forced = team.forceAnonymous;
          final p = context.flow;
          return FlowList(bottom: 32, children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'Tiêu đề')),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: team.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Gửi cho'),
              items: [
                for (final t in data.teams)
                  DropdownMenuItem(
                      value: t.id,
                      child: Text('${t.name} · ${t.members.length + 1} người', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() {
                _teamId = v;
                _loadCount();
              }),
            ),
            SectionHeader('Khung giờ (${_slots.length}/${AskProtocol.maxSlots})'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in const [30, 60, 90, 120])
                PillButton(label: minutesText(m), selected: _minutes == m, onTap: () => setState(() => _minutes = m)),
            ]),
            const SizedBox(height: 8),
            for (var i = 0; i < _slots.length; i++)
              FlowCard(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                child: Row(children: [
                  ToneChip('K${i + 1}', tone: Tone.klass),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        '${weekdayName(_slots[i].start)} ${dm(_slots[i].start)} · ${hm(_slots[i].start)}–${hm(_slots[i].end)}',
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ),
                  IconButton(
                    tooltip: 'Bỏ khung',
                    icon: Icon(LucideIcons.x, color: p.ink3),
                    onPressed: () => setState(() => _slots.removeAt(i)),
                  ),
                ]),
              ),
            Wrap(spacing: 8, runSpacing: 4, children: [
              TextButton.icon(
                onPressed: _slots.length >= AskProtocol.maxSlots ? null : _addSlot,
                icon: const Icon(LucideIcons.plus),
                label: const Text('Thêm khung'),
              ),
              if (team.kind != 'class')
                TextButton.icon(
                  onPressed: _slots.length >= AskProtocol.maxSlots ? null : () => _suggest(data, team),
                  icon: const Icon(LucideIcons.sparkles),
                  label: const Text('Gợi ý từ bản đồ giờ rảnh'),
                ),
            ]),
            const Muted('Hỏi ít khung để lộ ít thông tin về lịch của mọi người.', size: 12),
            const SectionHeader('Lựa chọn kèo (tuỳ chọn, tối đa 3)'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in _options)
                InputChip(
                  label: Text(o),
                  avatar: const Icon(LucideIcons.mapPin, size: 16),
                  onDeleted: () => setState(() => _options.remove(o)),
                ),
            ]),
            if (_options.length < AskProtocol.maxOptions)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _option,
                  decoration: InputDecoration(
                    hintText: 'Ví dụ: Thư viện cơ sở B',
                    suffixIcon: IconButton(
                      icon: const Icon(LucideIcons.plus),
                      onPressed: () => setState(() {
                        final v = _option.text.trim();
                        if (v.isNotEmpty && !_options.contains(v)) _options.add(v);
                        _option.clear();
                      }),
                    ),
                  ),
                  onSubmitted: (v) => setState(() {
                    if (v.trim().isNotEmpty && !_options.contains(v.trim())) _options.add(v.trim());
                    _option.clear();
                  }),
                ),
              ),
            const SizedBox(height: 14),
            FlowCard(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Ẩn danh', style: TextStyle(fontWeight: FontWeight.w600)),
                    Muted(
                        forced
                            ? 'Bắt buộc với cả lớp hoặc nhóm trên 12 người: chỉ hiện số người'
                            : 'Chỉ hiện số người mỗi khung, không hiện tên',
                        size: 12),
                  ]),
                ),
                Switch(value: forced || _anonymous, onChanged: forced ? null : (v) => setState(() => _anonymous = v)),
              ]),
            ),
            NoteBox.text(
              'Lần hỏi ${_todayCount + 1}/3 hôm nay cho nhóm này. Mã có hạn 24 giờ.',
              icon: LucideIcons.shield,
              tone: _todayCount >= 3 ? Tone.alert : null,
            ),
            const SizedBox(height: 14),
            ToneButton(
              label: 'Tạo mã mời',
              icon: LucideIcons.qrCode,
              expand: true,
              onPressed: _todayCount >= 3 ? null : () => _create(team),
            ),
          ]);
        },
      ),
    );
  }
}
