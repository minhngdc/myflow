import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/meet_suggester.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/meet_widgets.dart';
import '../widgets/ui.dart';
import 'ask_result_screen.dart';
import 'groups_screen.dart';

/// Tạo lời hẹn (C1): trưởng nhóm không xin lịch của ai. App gợi ý giờ hợp lý theo mục đích buổi hẹn,
/// chỉ trong giờ nhận hẹn của mọi người, không gợi ý 23h–6h trừ khi bật "tính cả khuya".
/// Tối đa 5 khung, tối đa 3 lựa chọn kèo, ẩn danh tuỳ chọn (bắt buộc với cả lớp). Tối đa 3 lời hẹn mỗi nhóm mỗi ngày.
class AskCreateScreen extends ConsumerStatefulWidget {
  const AskCreateScreen({super.key, this.teamId, this.prefill, this.title, this.kind = 'meet', this.purpose});
  final String? teamId;
  final TimeRange? prefill;
  final String? title;
  final String kind;
  final MeetPurpose? purpose;

  @override
  ConsumerState<AskCreateScreen> createState() => _AskCreateScreenState();
}

class _AskCreateScreenState extends ConsumerState<AskCreateScreen> {
  late final TextEditingController _title = TextEditingController(text: widget.title ?? _defaultTitle(_purpose));
  final _option = TextEditingController();
  final List<TimeRange> _slots = [];
  final List<String> _options = [];
  late MeetPurpose _purpose = widget.purpose ?? MeetPurpose.study;
  late int _minutes = MeetPreset.of(_purpose).minutes;
  bool _late = false;
  bool _anonymous = false;
  bool _titleEdited = false;
  String? _teamId;
  int _todayCount = 0;

  static String _defaultTitle(MeetPurpose p) => switch (p) {
        MeetPurpose.study => 'Học nhóm',
        MeetPurpose.work => 'Họp nhóm',
        MeetPurpose.coffee => 'Đi cà phê',
        MeetPurpose.meal => 'Đi ăn',
        MeetPurpose.hangout => 'Đi chơi',
      };

  @override
  void initState() {
    super.initState();
    _teamId = widget.teamId;
    _titleEdited = widget.title != null;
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

  void _toggle(TimeRange r) => setState(() {
        final i = _slots.indexWhere((x) => x.start == r.start && x.end == r.end);
        if (i >= 0) {
          _slots.removeAt(i);
        } else if (_slots.length < AskProtocol.maxSlots) {
          _slots.removeWhere((x) => x.overlaps(r));
          _slots.add(r);
          _slots.sort((a, b) => a.start.compareTo(b.start));
        } else {
          showFlowSnack(context, 'Tối đa ${AskProtocol.maxSlots} khung để không lộ nhiều về lịch của mọi người.');
        }
      });

  Future<void> _addSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: dateOnly(now),
      lastDate: now.add(const Duration(days: 60)),
      helpText: 'Chọn ngày hẹn',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 19, minute: 30), helpText: 'Giờ bắt đầu');
    if (time == null || !mounted) return;
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final end = start.add(Duration(minutes: _minutes));
    final endMin = end.hour * 60 + end.minute + (sameDay(end, start) ? 0 : 24 * 60);
    if (time.hour < 6 || endMin > 23 * 60) {
      final ok = await confirmDialog(
        context,
        'Hẹn vào giờ khuya?',
        message: '${hm(start)}–${hm(end)} rơi vào giờ nghỉ (23:00–6:00). Nhiều người sẽ trả lời “không”. Vẫn thêm?',
        ok: 'Vẫn thêm',
      );
      if (!ok) return;
    }
    _toggle(TimeRange(start, end));
  }

  Future<void> _create(Team team) async {
    if (_slots.isEmpty) {
      showFlowSnack(context, 'Chọn ít nhất một khung giờ');
      return;
    }
    final repo = await ref.read(repoProvider.future);
    final createdToday = await repo.asksCreatedOn(team.id, DateTime.now());
    if (createdToday >= 3) {
      if (mounted) {
        showFlowSnack(
            context, 'Mỗi nhóm chỉ gửi tối đa 3 lời hẹn một ngày, để không ai đoán ngược được lịch của bạn bè.');
      }
      return;
    }
    final invite = AskInvite(
      id: newId(),
      title: _title.text.trim().isEmpty ? _defaultTitle(_purpose) : _title.text.trim(),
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
    final now = DateTime.now();
    final slotsText = [
      for (var i = 0; i < invite.slots.length; i++)
        '${i + 1}. ${slotDayLabel(invite.slots[i].start, now)} ${hm(invite.slots[i].start)}–${hm(invite.slots[i].end)}'
    ].join('\n');
    await showCodeShareSheet(
      context,
      title: 'Đã tạo lời hẹn',
      subtitle: '${team.name} · ${invite.slots.length} khung giờ · hết hạn sau 24 giờ',
      code: code,
      message: '${invite.title}: mọi người rảnh khung nào?\n$slotsText\n'
          'Có MyFlow thì quét mã hoặc chép cả tin này rồi dán vào app, máy tự trả lời:\n$code',
      note: 'Mã chỉ chứa các khung giờ và lựa chọn bạn đặt. Máy từng người tự trả lời, không ai thấy lịch của ai.',
      secondaryLabel: 'Xem kết quả',
      onSecondary: () => nav.pushReplacement(MaterialPageRoute(builder: (_) => AskResultScreen(askId: invite.id))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hẹn nhóm')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (data.teams.isEmpty) {
            return EmptyState(
              icon: LucideIcons.usersRound,
              tone: Tone.group,
              title: 'Chưa có nhóm',
              message: 'Tạo nhóm trước để gửi lời hẹn.',
              actions: [ToneButton(label: 'Tạo nhóm', onPressed: () => createTeamDialog(context, ref))],
            );
          }
          final team = data.team(_teamId ?? '') ?? data.teams.first;
          if (_teamId != team.id) {
            _teamId = team.id;
            WidgetsBinding.instance.addPostFrameCallback((_) => _loadCount());
          }
          return _form(context, data, team);
        },
      ),
    );
  }

  Widget _form(BuildContext context, AppData data, Team team) {
    final p = context.flow;
    final now = DateTime.now();
    final forced = team.forceAnonymous;
    final preset = MeetPreset.of(_purpose);
    final suggestions = team.kind == 'class'
        ? suggestForTeam(data, null, preset, minutes: _minutes, lateNight: _late, count: 5, now: now)
        : suggestForTeam(data, team, preset, minutes: _minutes, lateNight: _late, count: 5, now: now);
    bool picked(TimeRange r) => _slots.any((x) => x.start == r.start && x.end == r.end);
    final custom =
        _slots.where((s) => !suggestions.any((x) => x.range.start == s.start && x.range.end == s.end)).toList();
    return FlowList(bottom: 32, top: 0, children: [
      TextField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => _titleEdited = true,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
        decoration: const InputDecoration(labelText: 'Hẹn làm gì?'),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: team.id,
        isExpanded: true,
        decoration:
            const InputDecoration(labelText: 'Gửi cho nhóm', prefixIcon: Icon(LucideIcons.usersRound, size: 20)),
        items: [
          for (final t in data.teams)
            DropdownMenuItem(
                value: t.id, child: Text('${t.name} · ${t.members.length + 1} người', overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() {
          _teamId = v;
          _loadCount();
        }),
      ),
      const SectionHeader('Mục đích'),
      PurposeChips(
        selected: _purpose,
        onChanged: (v) => setState(() {
          _purpose = v;
          _minutes = MeetPreset.of(v).minutes;
          if (!_titleEdited) _title.text = _defaultTitle(v);
        }),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Text('Thời lượng', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink2)),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final m in const [30, 60, 90, 120, 180])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: _minutes == m,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _minutes = m),
                    label: Text(minutesText(m)),
                  ),
                ),
            ]),
          ),
        ),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _late,
        onChanged: (v) => setState(() => _late = v),
        title: const Text('Tính cả giờ khuya', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text('Cho phép gợi ý kéo dài tới 24:00'),
      ),
      SectionHeader('Gợi ý giờ', count: suggestions.isEmpty ? null : suggestions.length),
      if (suggestions.isEmpty)
        const NoteBox(
          icon: LucideIcons.calendarX,
          child: Text('7 ngày tới không có khung nào hợp. Thử mục đích khác, giảm thời lượng hoặc tự chọn giờ.'),
        )
      else
        ListGroup(inset: 72, children: [
          for (final s in suggestions)
            SuggestionTile(s: s, now: now, added: picked(s.range), onTap: () => _toggle(s.range)),
        ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Muted(
          team.kind == 'class'
              ? 'Cả lớp không chia sẻ giờ rảnh, nên app chỉ dựa vào lịch của bạn.'
              : 'Dựa trên lịch của bạn và ${teamCodes(team, now).length} người đã chia sẻ giờ rảnh. '
                  'Giờ nhận hẹn của bạn: ${hmMin(data.meetFrom)}–${hmMin(data.meetTo)}.',
          size: 12.5,
        ),
      ),
      SectionHeader('Khung đã chọn',
          count: _slots.length,
          action: 'Tự chọn giờ',
          onAction: _slots.length >= AskProtocol.maxSlots ? null : _addSlot),
      if (_slots.isEmpty)
        const Muted('Chạm vào gợi ý ở trên, hoặc tự chọn giờ. Hỏi ít khung để lộ ít thông tin về lịch của mọi người.',
            size: 13)
      else
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < _slots.length; i++)
            InputChip(
              label: Text(
                  '${i + 1}. ${shortWeekday(_slots[i].start)} ${dm(_slots[i].start)} · ${hm(_slots[i].start)}–${hm(_slots[i].end)}'),
              onDeleted: () => setState(() => _slots.removeAt(i)),
              deleteIcon: const Icon(LucideIcons.x, size: 16),
              backgroundColor: custom.contains(_slots[i]) ? p.soft(Tone.klass) : p.soft(Tone.group),
            ),
        ]),
      const SectionHeader('Đi đâu, làm gì? (tuỳ chọn, tối đa 3)'),
      if (_options.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in _options)
            InputChip(
              label: Text(o),
              avatar: const Icon(LucideIcons.mapPin, size: 16),
              onDeleted: () => setState(() => _options.remove(o)),
              deleteIcon: const Icon(LucideIcons.x, size: 16),
            ),
        ]),
      if (_options.length < AskProtocol.maxOptions)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            controller: _option,
            decoration: InputDecoration(
              hintText: 'Đi đâu, làm gì? Ví dụ: Thư viện cơ sở B',
              suffixIcon: IconButton(
                tooltip: 'Thêm lựa chọn',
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
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: forced || _anonymous,
        onChanged: forced ? null : (v) => setState(() => _anonymous = v),
        title: const Text('Ẩn danh', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            forced ? 'Bắt buộc với cả lớp hoặc nhóm trên 12 người' : 'Chỉ hiện số người mỗi khung, không hiện tên'),
      ),
      NoteBox.text(
        _todayCount >= 3
            ? 'Hôm nay nhóm này đã có 3 lời hẹn, hãy đợi tới mai.'
            : 'Lời hẹn thứ ${_todayCount + 1}/3 hôm nay cho nhóm này. Mã hết hạn sau 24 giờ.',
        icon: LucideIcons.shieldCheck,
        tone: _todayCount >= 3 ? Tone.alert : null,
      ),
      const SizedBox(height: 14),
      ToneButton(
        label: _slots.isEmpty ? 'Chọn khung giờ để gửi' : 'Tạo lời hẹn · ${_slots.length} khung',
        icon: LucideIcons.send,
        tone: Tone.group,
        expand: true,
        onPressed: _todayCount >= 3 || _slots.isEmpty ? null : () => _create(team),
      ),
    ]);
  }
}
