import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/meet_suggester.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../calendar/event_detail_screen.dart';
import '../memory/memory_actions.dart';
import '../memory/streak_sheet.dart';
import '../widgets/heatmap.dart';
import '../widgets/meet_widgets.dart';
import '../widgets/ui.dart';
import 'ask_create_screen.dart';
import 'ask_result_screen.dart';
import 'groups_screen.dart';
import 'my_code_screen.dart';
import 'quick_ask_screen.dart';
import 'quick_message.dart';
import 'swap_screen.dart';

/// Ba mức chia sẻ (H2): chỉ trả lời, bận/rảnh làm mờ, bận/rảnh đầy đủ.
const Map<String, String> shareLevelLabels = {
  'answer': 'Chỉ trả lời được/không',
  'blur2': 'Bận/rảnh làm mờ (khối 2 giờ)',
  'busy': 'Bận/rảnh đầy đủ',
};

String shareLevelLabel(String level) => shareLevelLabels[level] ?? (level == 'blur1' ? 'Bận/rảnh làm mờ (khối 1 giờ)' : level);

/// Bản đồ giờ rảnh tuần [monday] của nhóm: mình và các thành viên đã gửi mã giờ rảnh tuần đó.
(List<double>, int) teamHeat(AppData data, Team team, DateTime monday) {
  final mine = WeekAvailability(
    monday,
    AvailabilityCodec.busyBits(data.busyOccurrences(monday, addDays(monday, 7)).map((o) => o.range).toList(), monday),
    1,
    addDays(monday, 7),
  );
  final people = <WeekAvailability>[mine];
  for (final m in team.members) {
    final code = m.availabilityCode;
    if (code == null) continue;
    final w = AvailabilityCodec.decode(code);
    if (w != null && sameDay(w.weekStart, monday)) people.add(w);
  }
  return (AvailabilityCodec.heat(people), people.length);
}

/// Chi tiết nhóm: buổi hẹn sắp tới và nhắn nhanh (H7), Hội gặp đều (N2), giờ hẹn hợp nhất, bản đồ giờ rảnh (H3),
/// thành viên và mức chia sẻ (H2), lời hỏi đã gửi (H1, H5), khoảnh khắc của nhóm (N3).
class TeamDetailScreen extends ConsumerStatefulWidget {
  const TeamDetailScreen({super.key, required this.teamId});
  final String teamId;

  @override
  ConsumerState<TeamDetailScreen> createState() => _TeamDetailScreenState();
}

class _TeamDetailScreenState extends ConsumerState<TeamDetailScreen> {
  (int, int)? _sel;
  MeetPurpose _purpose = MeetPurpose.study;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (data) {
        final team = data.team(widget.teamId);
        if (team == null) {
          return Scaffold(
              appBar: AppBar(), body: const EmptyState(icon: LucideIcons.userX, title: 'Nhóm này không còn nữa'));
        }
        return _body(context, data, team);
      },
    );
  }

  Widget _body(BuildContext context, AppData data, Team team) {
    final p = context.flow;
    final now = DateTime.now();
    final monday = startOfWeek(now);
    final (heat, people) = teamHeat(data, team, monday);
    const n = WeekAvailability.slotsPerDay;
    final sel = _sel;
    final preset = MeetPreset.of(_purpose);
    final suggestions = suggestForTeam(data, team, preset, now: now);
    final withCode = teamCodes(team, now).length;
    final meetings = data
        .occurrences(addDays(dateOnly(now), -400), addDays(dateOnly(now), 30))
        .where((o) => o.event.teamId == team.id && o.event.kind == EventKind.meeting)
        .toList();
    final nextMeet = meetings.where((o) => o.end.isAfter(now)).firstOrNull;
    final past = meetings.where((o) => !o.end.isAfter(now)).toList();
    final streak = data.meetStreak(team, now);
    final moments = [
      for (final o in past.reversed)
        if (data.momentFor(o) != null) (o, data.momentFor(o)!)
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(team.name),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: (v) => switch (v) {
              'edit' => _editTeam(context, team),
              'nudge' => _toggleNudge(context, data, team),
              _ => _deleteTeam(context, team),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Đổi tên, loại nhóm')),
              PopupMenuItem(value: 'nudge', child: Text('Bật, tắt nhắc rủ nhóm này')),
              PopupMenuItem(value: 'delete', child: Text('Xoá nhóm')),
            ],
          ),
        ],
      ),
      body: FlowList(bottom: 32, top: 0, children: [
        Row(children: [
          LeadIcon(teamIcon(team.kind), tone: teamTone(team.kind), size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${team.members.length + 1} người · ${teamKindShort[team.kind] ?? ''}',
                  style: context.text.titleMedium),
              Muted('$withCode/${team.members.length} đã chia sẻ giờ rảnh tuần này', size: 13),
            ]),
          ),
          AvatarStack([data.myName, ...team.members.map((m) => m.name)], size: 30),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ToneButton(
            label: 'Hỏi giờ',
            icon: LucideIcons.calendarPlus,
            tone: Tone.group,
            small: true,
            onPressed: () => pushScreen(context, AskCreateScreen(teamId: team.id, purpose: _purpose)),
          ),
          PillButton(
              label: 'Hỏi nhanh',
              icon: LucideIcons.zap,
              onTap: () => pushScreen(context, QuickAskScreen(teamId: team.id))),
          if (team.kind == 'work')
            PillButton(
                label: 'Nhờ thay ca',
                icon: LucideIcons.arrowLeftRight,
                onTap: () => pushScreen(context, SwapScreen(teamId: team.id))),
          PillButton(
              label: 'Chia sẻ giờ rảnh',
              icon: LucideIcons.qrCode,
              onTap: () => pushScreen(context, MyCodeScreen(teamId: team.id))),
          PillButton(label: 'Thêm người', icon: LucideIcons.userPlus, onTap: () => _addMember(context, team.id)),
        ]),

        // ---- Buổi hẹn sắp tới, nhắn nhanh (H7) ----
        if (nextMeet != null) ...[
          const SectionHeader('Buổi hẹn sắp tới'),
          FlowCard(
            tone: Tone.group,
            onTap: () => pushScreen(context, EventDetailScreen(eventId: nextMeet.event.id, focus: nextMeet.start)),
            child: Row(children: [
              LeadIcon(LucideIcons.calendarCheck, tone: Tone.group, background: p.surface),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nextMeet.event.title, style: context.text.titleMedium),
                  Muted('${whenLabel(nextMeet.start, now)}–${hm(nextMeet.end)}'
                      '${nextMeet.location == null ? '' : ' · ${nextMeet.location}'}'),
                ]),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: p.ink3),
            ]),
          ),
          QuickMessageCard(meeting: nextMeet),
        ],

        // ---- Hội gặp đều (N2) ----
        if (data.flag('streaks'))
          FlowCard(
            margin: const EdgeInsets.only(top: 12, bottom: 4),
            onTap: () => showStreakSheet(context),
            child: Row(children: [
              const LeadIcon(LucideIcons.heartHandshake, tone: Tone.group),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Gặp đều · ${streak.current} tháng', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Muted(
                      past.isEmpty
                          ? 'Chưa có buổi hẹn nào đã qua. Chỉ hiện trên máy bạn.'
                          : 'Lần gần nhất ${dayLabel(past.last.start, now).toLowerCase()} · kỷ lục ${streak.best} tháng',
                      size: 12.5),
                ]),
              ),
              ToneChip(streak.currentDone ? 'Tháng này đã gặp' : 'Tháng này chưa gặp',
                  tone: streak.currentDone ? Tone.group : Tone.neutral),
            ]),
          ),

        // ---- Giờ hẹn hợp nhất ----
        ...[
          const SectionHeader('Giờ hẹn hợp nhất'),
          PurposeChips(selected: _purpose, onChanged: (v) => setState(() => _purpose = v)),
          const SizedBox(height: 8),
          if (suggestions.isEmpty)
            const NoteBox(
              icon: LucideIcons.calendarX,
              child: Text('7 ngày tới chưa có khung nào hợp với mục đích này. Thử mục đích khác hoặc tự chọn giờ.'),
            )
          else
            ListGroup(inset: 72, children: [
              for (final s in suggestions)
                SuggestionTile(
                  s: s,
                  now: now,
                  onTap: () => pushScreen(context,
                      AskCreateScreen(teamId: team.id, prefill: s.range, purpose: _purpose, title: preset.label)),
                ),
            ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Muted(
              'Chỉ gợi ý trong khung hợp với “${preset.label.toLowerCase()}” và giờ nhận hẹn của mọi người, '
              'không bao giờ gợi ý 23:00–6:00. Người chưa chia sẻ giờ rảnh sẽ tự trả lời khi nhận lời hẹn.',
              size: 12.5,
            ),
          ),
        ],

        // ---- Bản đồ giờ rảnh (H3) ----
        ...[
          SectionHeader('Bản đồ giờ rảnh tuần này', count: people),
          FlowCard(
            child: Column(children: [
              AvailabilityHeatmap(
                heat: heat,
                people: people,
                selected: sel,
                onTap: (d, s) => setState(() => _sel = (d, s)),
              ),
              if (sel != null) ...[
                const SizedBox(height: 10),
                Builder(builder: (context) {
                  final st = WeekAvailability.slotStart(monday, sel.$1, sel.$2);
                  final free = (heat[sel.$1 * n + sel.$2] * people).round();
                  return Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${weekdayName(st)} ${dm(st)} · ${hm(st)}',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                        Muted('$free/$people người rảnh', size: 12.5),
                      ]),
                    ),
                    ToneButton(
                      label: 'Hỏi giờ này',
                      tone: Tone.group,
                      small: true,
                      onPressed: () => pushScreen(
                          context,
                          AskCreateScreen(
                            teamId: team.id,
                            purpose: _purpose,
                            prefill: TimeRange(st, st.add(Duration(minutes: preset.minutes))),
                          )),
                    ),
                  ]);
                }),
              ],
            ]),
          ),
          Muted('Gồm bạn và ${people - 1} người đã gửi mã giờ rảnh tuần này. Chạm một ô để Hỏi giờ đúng vùng đó.',
              size: 12.5),
        ],

        // ---- Thành viên ----
        SectionHeader('Thành viên', count: team.members.length + 1),
        ListGroup(inset: 60, children: [
          ListRow(
            lead: LetterAvatar(data.myName, size: 36, solid: true),
            title: '${data.myName} (bạn)',
            subtitle: team.myRole == 'organizer' ? 'Trưởng nhóm' : 'Thành viên',
          ),
          for (var i = 0; i < team.members.length; i++)
            ListRow(
              lead: LetterAvatar(team.members[i].name, tone: LetterAvatar.toneFor(i + 1), size: 36),
              title: team.members[i].name,
              subtitle: _memberStatus(team.members[i], monday),
              trailing: IconButton(
                tooltip: 'Sửa hoặc xoá',
                icon: Icon(LucideIcons.ellipsisVertical, color: p.ink3),
                onPressed: () => _editMember(context, team.members[i]),
              ),
            ),
        ]),

        // ---- Lời hỏi ----
        SectionHeader('Lời hỏi đã gửi', count: team.asks.isEmpty ? null : team.asks.length),
        if (team.asks.isEmpty)
          const Muted('Chưa có lời hỏi nào. Bấm Hỏi giờ để tạo.')
        else
          ListGroup(inset: 66, children: [for (final a in team.asks) _AskTile(ask: a)]),

        // ---- Khoảnh khắc của nhóm (N3) ----
        if (moments.isNotEmpty) ...[
          SectionHeader('Khoảnh khắc', count: moments.length),
          SizedBox(
            height: 92,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (o, m) in moments.take(12))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(children: [
                    MomentThumb(m, size: 68, radius: 16),
                    const SizedBox(height: 4),
                    Text(dm(o.start), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.ink3)),
                  ]),
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  String _memberStatus(Member m, DateTime monday) {
    final level = shareLevelLabel(m.shareLevel);
    if (m.shareLevel == 'answer' || m.availabilityCode == null) return level;
    final w = AvailabilityCodec.decode(m.availabilityCode!);
    if (w == null) return '$level · mã lỗi';
    if (!w.expires.isAfter(DateTime.now())) return '$level · mã đã hết hạn';
    return sameDay(w.weekStart, monday) ? '$level · tuần này' : '$level · tuần ${dm(w.weekStart)}';
  }

  Future<void> _addMember(BuildContext context, String teamId) async {
    final name = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm thành viên'),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Tên', helperText: 'Người này trả lời bằng mã hoặc nhắn tay.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, name.text.trim()), child: const Text('Thêm')),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    final repo = await ref.read(repoProvider.future);
    await repo.upsertMember(Member(id: newId(), teamId: teamId, name: value));
    ref.invalidate(appDataProvider);
  }

  Future<void> _editMember(BuildContext context, Member member) async {
    final name = TextEditingController(text: member.name);
    var level = member.shareLevel;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Sửa thành viên'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: shareLevelLabels.containsKey(level) ? level : (level == 'blur1' ? 'blur2' : 'answer'),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Người này chia sẻ'),
              items: shareLevelLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => level = v ?? level),
            ),
            if (level == 'answer')
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Muted('Mức này không giữ mã giờ rảnh: mã cũ của người này sẽ bị bỏ.', size: 12.5),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Xoá')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (action == null) return;
    final repo = await ref.read(repoProvider.future);
    if (action == 'delete') {
      await repo.deleteMember(member.id);
    } else {
      await repo.upsertMember(Member(
        id: member.id,
        teamId: member.teamId,
        name: name.text.trim().isEmpty ? 'Thành viên' : name.text.trim(),
        shareLevel: level,
        installed: member.installed,
        availabilityCode: level == 'answer' ? null : member.availabilityCode,
      ));
    }
    ref.invalidate(appDataProvider);
  }

  Future<void> _editTeam(BuildContext context, Team team) async {
    final name = TextEditingController(text: team.name);
    var kind = team.kind;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Sửa nhóm'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên nhóm')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Loại nhóm'),
              items: [for (final e in teamKindLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => kind = v ?? kind),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final repo = await ref.read(repoProvider.future);
    await repo.updateTeam(team.id, name.text.trim().isEmpty ? team.name : name.text.trim(), kind);
    ref.invalidate(appDataProvider);
  }

  Future<void> _toggleNudge(BuildContext context, AppData data, Team team) async {
    final off = (data.settings['nudge_off'] ?? '').split(',').contains(team.id);
    if (off) {
      await turnOnNudge(ref, team.id);
    } else {
      await turnOffNudge(ref, team.id);
    }
    if (context.mounted) {
      showFlowSnack(context, off ? 'Đã bật nhắc rủ ${team.name}' : 'Đã tắt nhắc rủ ${team.name}');
    }
  }

  Future<void> _deleteTeam(BuildContext context, Team team) async {
    final nav = Navigator.of(context);
    if (!await confirmDialog(context, 'Xoá nhóm “${team.name}”?',
        message: 'Xoá thành viên, mã giờ rảnh và lời hỏi của nhóm trên máy này. Buổi hẹn đã chốt vẫn còn trong lịch.',
        ok: 'Xoá',
        danger: true)) {
      return;
    }
    final repo = await ref.read(repoProvider.future);
    await repo.deleteTeam(team.id);
    ref.invalidate(appDataProvider);
    nav.pop();
  }
}

class _AskTile extends ConsumerWidget {
  const _AskTile({required this.ask});
  final AskRecord ask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invite = AskProtocol.decodeInvite(ask.code);
    final replies = ref.watch(repliesProvider(ask.id)).value?.length ?? 0;
    final expired = invite != null && !invite.expires.isAfter(DateTime.now());
    final kind = invite?.kind == 'swap' ? 'Nhờ thay' : (invite?.kind == 'quick' ? 'Hỏi nhanh' : 'Hỏi giờ');
    return ListRow(
      lead: LeadIcon(invite?.kind == 'swap' ? LucideIcons.arrowLeftRight : LucideIcons.calendarPlus, tone: Tone.group),
      title: invite?.title ?? 'Lời hỏi',
      subtitle: '$kind · ${invite?.slots.length ?? 0} khung · gửi ${dm(ask.createdAt)}',
      trailing: expired
          ? const ToneChip('Hết hạn')
          : ToneChip(replies == 0 ? 'Chưa ai trả lời' : '$replies trả lời',
              icon: LucideIcons.messageCircleReply, tone: replies == 0 ? Tone.neutral : Tone.group),
      onTap: () => pushScreen(context, AskResultScreen(askId: ask.id)),
    );
  }
}
