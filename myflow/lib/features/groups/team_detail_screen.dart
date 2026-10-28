import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../projects/project_detail_screen.dart';
import '../widgets/heatmap.dart';
import '../widgets/ui.dart';
import 'ask_create_screen.dart';
import 'ask_result_screen.dart';
import 'groups_screen.dart';
import 'my_code_screen.dart';
import 'quick_ask_screen.dart';
import 'swap_screen.dart';

const Map<String, String> shareLevelLabels = {
  'answer': 'Chỉ trả lời được/không',
  'busy': 'Bận/rảnh đầy đủ',
  'blur1': 'Bận/rảnh làm mờ 1 giờ',
  'blur2': 'Bận/rảnh làm mờ 2 giờ',
};

/// Bản đồ giờ rảnh tuần này của nhóm: mình + các thành viên đã gửi mã lịch tuần này.
(List<double>, int) teamHeat(AppData data, Team team, DateTime monday) {
  final mine =
      AvailabilityCodec.busyBits(data.occurrences(monday, addDays(monday, 7)).map((o) => o.range).toList(), monday);
  final bitsList = <List<bool>>[mine];
  for (final m in team.members) {
    final code = m.availabilityCode;
    if (code == null) continue;
    final w = AvailabilityCodec.decode(code);
    if (w != null && sameDay(w.weekStart, monday)) bitsList.add(w.busy);
  }
  return (AvailabilityCodec.heat(bitsList), bitsList.length);
}

/// Chi tiết nhóm: thành viên, bản đồ giờ rảnh (C4), lời hỏi (C1–C5), dự án (D1).
class TeamDetailScreen extends ConsumerStatefulWidget {
  const TeamDetailScreen({super.key, required this.teamId});
  final String teamId;

  @override
  ConsumerState<TeamDetailScreen> createState() => _TeamDetailScreenState();
}

class _TeamDetailScreenState extends ConsumerState<TeamDetailScreen> {
  (int, int)? _sel;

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
<<<<<<< Updated upstream
              appBar: AppBar(),
              body: const EmptyState(icon: LucideIcons.userX, title: 'Nhóm không còn tồn tại'));
=======
              appBar: AppBar(), body: const EmptyState(icon: AppIcons.userX, title: 'Nhóm này không còn nữa'));
>>>>>>> Stashed changes
        }
        return _body(context, data, team);
      },
    );
  }

  Widget _body(BuildContext context, AppData data, Team team) {
    final p = context.flow;
    final monday = startOfWeek(DateTime.now());
    final (heat, people) = teamHeat(data, team, monday);
    const n = WeekAvailability.slotsPerDay;
    var best = (0, 2);
    var bestV = -1.0;
    final now = DateTime.now();
    for (var d = 0; d < 7; d++) {
      for (var s = 2; s < n - 2; s++) {
        final st = WeekAvailability.slotStart(monday, d, s);
        if (st.isBefore(now)) continue;
        if (heat[d * n + s] > bestV) {
          bestV = heat[d * n + s];
          best = (d, s);
        }
      }
    }
    final sel = _sel ?? best;
    final selStart = WeekAvailability.slotStart(monday, sel.$1, sel.$2);
    final selFree = (heat[sel.$1 * n + sel.$2] * people).round();
    final projects = data.projects.where((pr) => pr.teamId == team.id).toList();
    final hideMap = team.kind == 'class';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(team.name),
          Text('${team.members.length + 1} người · ${teamKindLabels[team.kind] ?? ''}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.ink2)),
        ]),
        actions: [
          PopupMenuButton<String>(
<<<<<<< Updated upstream
            onSelected: (v) => v == 'edit' ? _editTeam(context, team) : _deleteTeam(context, team),
=======
            icon: const Icon(AppIcons.ellipsisVertical),
            onSelected: (v) => switch (v) {
              'edit' => _editTeam(context, team),
              _ => _deleteTeam(context, team),
            },
>>>>>>> Stashed changes
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Đổi tên, loại nhóm')),
              PopupMenuItem(value: 'delete', child: Text('Xoá nhóm')),
            ],
          ),
        ],
      ),
      body: FlowList(bottom: 32, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          ToneButton(
            label: 'Hỏi giờ',
<<<<<<< Updated upstream
            icon: LucideIcons.vote,
=======
            icon: AppIcons.calendarPlus,
>>>>>>> Stashed changes
            tone: Tone.group,
            onPressed: () => pushScreen(context, AskCreateScreen(teamId: team.id)),
          ),
          PillButton(
<<<<<<< Updated upstream
              label: 'Hỏi nhanh',
              icon: LucideIcons.zap,
              onTap: () => pushScreen(context, QuickAskScreen(teamId: team.id))),
          if (team.kind == 'work')
            PillButton(
                label: 'Nhờ đổi ca',
                icon: LucideIcons.arrowLeftRight,
                onTap: () => pushScreen(context, SwapScreen(teamId: team.id))),
          PillButton(
              label: 'Mã lịch của tôi',
              icon: LucideIcons.qrCode,
              onTap: () => pushScreen(context, MyCodeScreen(teamId: team.id))),
          PillButton(label: 'Thêm thành viên', icon: LucideIcons.userPlus, onTap: () => _addMember(context, team.id)),
=======
              label: 'Chia sẻ giờ rảnh',
              icon: AppIcons.qrCode,
              onTap: () => pushScreen(context, MyCodeScreen(teamId: team.id))),
          PillButton(label: 'Thêm người', icon: AppIcons.userPlus, onTap: () => _addMember(context, team.id)),
>>>>>>> Stashed changes
        ]),
        SectionHeader('Bản đồ giờ rảnh chung · $people người'),
        if (hideMap)
          NoteBox.text('Nhóm cả lớp chỉ dùng Hỏi giờ ẩn danh và chỉ đếm số người, nên bản đồ bị ẩn.',
              icon: LucideIcons.eyeOff)
        else ...[
          FlowCard(
<<<<<<< Updated upstream
            child: AvailabilityHeatmap(
              heat: heat,
              people: people,
              selected: sel,
              onTap: (d, s) => setState(() => _sel = (d, s)),
=======
            tone: Tone.group,
            onTap: () => pushScreen(context, EventDetailScreen(eventId: nextMeet.event.id, focus: nextMeet.start)),
            child: Row(children: [
              LeadIcon(AppIcons.calendarCheck, tone: Tone.group, background: p.surface),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nextMeet.event.title, style: context.text.titleMedium),
                  Muted('${whenLabel(nextMeet.start, now)}–${hm(nextMeet.end)}'
                      '${nextMeet.location == null ? '' : ' · ${nextMeet.location}'}'),
                ]),
              ),
              Icon(AppIcons.chevronRight, size: 18, color: p.ink3),
            ]),
          ),
        ],

        // ---- Giờ hẹn hợp nhất ----
        ...[
          const SectionHeader('Giờ hẹn hợp nhất'),
          PurposeChips(selected: _purpose, onChanged: (v) => setState(() => _purpose = v)),
          const SizedBox(height: 8),
          if (suggestions.isEmpty)
            const NoteBox(
              icon: AppIcons.calendarX,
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
>>>>>>> Stashed changes
            ),
          ),
          FlowCard(
            tone: Tone.group,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${weekdayName(selStart)} ${dm(selStart)} · ${hm(selStart)}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Muted('$selFree/$people người rảnh${_sel == null ? ' · vùng đông nhất' : ''}', size: 12),
                ]),
              ),
              ToneButton(
                label: 'Hỏi giờ',
                tone: Tone.group,
                small: true,
                onPressed: () => pushScreen(
                    context,
                    AskCreateScreen(
                      teamId: team.id,
                      prefill: TimeRange(selStart, selStart.add(const Duration(minutes: 90))),
                    )),
              ),
            ]),
          ),
          Muted(
              'Gồm bạn và ${people - 1} thành viên đã gửi mã lịch tuần này. Người chỉ trả lời được/không không xuất hiện ở đây.',
              size: 12),
        ],
        SectionHeader('Thành viên · ${team.members.length}'),
        ListGroup(children: [
          ListRow(
            lead: LetterAvatar(data.myName),
            title: '${data.myName} (bạn)',
            subtitle: team.myRole == 'organizer' ? 'Trưởng nhóm' : 'Thành viên',
          ),
          for (var i = 0; i < team.members.length; i++)
            ListRow(
              lead: LetterAvatar(team.members[i].name, tone: LetterAvatar.toneFor(i + 1)),
              title: team.members[i].name,
              subtitle: '${shareLevelLabels[team.members[i].shareLevel] ?? team.members[i].shareLevel}'
                  '${_codeStatus(team.members[i], monday)}',
              trailing: IconButton(
                tooltip: 'Sửa hoặc xoá',
<<<<<<< Updated upstream
                icon: const Icon(LucideIcons.ellipsisVertical),
=======
                icon: Icon(AppIcons.ellipsisVertical, color: p.ink3),
>>>>>>> Stashed changes
                onPressed: () => _editMember(context, team.members[i]),
              ),
            ),
        ]),
        SectionHeader('Lời hỏi · ${team.asks.length}'),
        if (team.asks.isEmpty)
          const Muted('Chưa có lời hỏi nào. Bấm Hỏi giờ để tạo mã mời.')
        else
          ListGroup(children: [for (final a in team.asks) _AskTile(ask: a, teamName: team.name)]),
        if (projects.isNotEmpty) ...[
          const SectionHeader('Dự án nhóm'),
          ListGroup(children: [
            for (final pr in projects)
              ListRow(
                lead: const LeadIcon(LucideIcons.folderOpen, tone: Tone.shift),
                title: pr.title,
                subtitle: 'Hạn chính ${weekdayName(pr.due)} ${dm(pr.due)}',
                chevron: true,
                onTap: () => pushScreen(context, ProjectDetailScreen(projectId: pr.id)),
              ),
          ]),
        ],
      ]),
    );
  }

  String _codeStatus(Member m, DateTime monday) {
    if (m.shareLevel == 'answer' || m.availabilityCode == null) return '';
    final w = AvailabilityCodec.decode(m.availabilityCode!);
    if (w == null) return ' · mã hỏng';
    if (!w.expires.isAfter(DateTime.now())) return ' · mã hết hạn';
    return sameDay(w.weekStart, monday) ? ' · mã tuần này' : ' · mã tuần ${dm(w.weekStart)}';
  }

  Future<void> _addMember(BuildContext context, String teamId) async {
    final name = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm thành viên'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Tên')),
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
              initialValue: shareLevelLabels.containsKey(level) ? level : 'answer',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Mức chia sẻ'),
              items: shareLevelLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => level = v ?? level),
            ),
            if (level == 'answer')
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Muted('Mức này không giữ mã lịch: mã cũ của người này sẽ bị bỏ.', size: 12),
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

  Future<void> _deleteTeam(BuildContext context, Team team) async {
    final nav = Navigator.of(context);
    if (!await confirmDialog(context, 'Xoá nhóm “${team.name}”?',
        message: 'Xoá thành viên, mã lịch và lời hỏi của nhóm trên máy này. Buổi hẹn đã chốt vẫn giữ trong lịch.',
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
  const _AskTile({required this.ask, required this.teamName});
  final AskRecord ask;
  final String teamName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invite = AskProtocol.decodeInvite(ask.code);
    final replies = ref.watch(repliesProvider(ask.id)).value?.length ?? 0;
    final expired = invite != null && !invite.expires.isAfter(DateTime.now());
    final kind = invite?.kind == 'swap' ? 'Nhờ đổi ca' : (invite?.kind == 'quick' ? 'Hỏi nhanh' : 'Hỏi giờ');
    return ListRow(
<<<<<<< Updated upstream
      lead: LeadIcon(invite?.kind == 'swap' ? LucideIcons.arrowLeftRight : LucideIcons.vote, tone: Tone.group),
      title: invite?.title ?? 'Lời hỏi',
      subtitle: '$kind · ${invite?.slots.length ?? 0} khung · $replies trả lời · tạo ${dm(ask.createdAt)}',
      trailing: expired ? const ToneChip('Hết hạn') : ToneChip('$replies', icon: LucideIcons.reply, tone: Tone.group),
=======
      lead: LeadIcon(invite?.kind == 'swap' ? AppIcons.arrowLeftRight : AppIcons.calendarPlus, tone: Tone.group),
      title: invite?.title ?? 'Lời hỏi',
      subtitle: '$kind · ${invite?.slots.length ?? 0} khung · gửi ${dm(ask.createdAt)}',
      trailing: expired
          ? const ToneChip('Hết hạn')
          : ToneChip(replies == 0 ? 'Chưa ai trả lời' : '$replies trả lời',
              icon: AppIcons.messageCircleReply, tone: replies == 0 ? Tone.neutral : Tone.group),
>>>>>>> Stashed changes
      onTap: () => pushScreen(context, AskResultScreen(askId: ask.id)),
    );
  }
}
