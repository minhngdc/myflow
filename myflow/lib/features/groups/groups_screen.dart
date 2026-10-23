import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/conflict_detector.dart';
import '../../domain/models.dart';
import '../../domain/scene_state.dart';
import '../../state/providers.dart';
import '../memory/memory_actions.dart';
import '../widgets/mascot.dart';
import '../widgets/scene_svg.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';
import 'ask_answer_screen.dart';
import 'ask_create_screen.dart';
import 'my_code_screen.dart';
import 'qr_scan_screen.dart';
import 'quick_ask_screen.dart';
import 'quick_message.dart';
import 'reschedule_sheet.dart';
import 'team_detail_screen.dart';

const Map<String, String> teamKindLabels = {
  'group': 'Bạn bè, nhóm học',
  'family': 'Gia đình',
  'work': 'Chỗ làm theo ca',
};

const Map<String, String> teamKindShort = {'group': 'Bạn bè', 'family': 'Gia đình', 'work': 'Chỗ làm'};

IconData teamIcon(String kind) => switch (kind) {
      'family' => LucideIcons.house,
      'work' => LucideIcons.coffee,
      _ => LucideIcons.usersRound,
    };

Tone teamTone(String kind) => switch (kind) {
      'family' => Tone.klass,
      'work' => Tone.shift,
      _ => Tone.group,
    };

/// Nhóm (màn 9). Không có chat trong app, không có lịch dùng chung, không chia tiền: những thứ đó Zalo và TimeTree
/// đã làm tốt. Ở đây chỉ có Hỏi giờ, Hỏi nhanh, giờ rảnh, nhắn nhanh gửi sang Zalo.
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final p = context.flow;
        final now = DateTime.now();
        final clashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(dateOnly(now), 14)));
        final nudges = data.nudges(now);
        Occurrence? soon;
        for (final o in data.occurrences(now.subtract(const Duration(hours: 1)), now.add(const Duration(hours: 24)))) {
          if (o.event.kind == EventKind.meeting && o.end.isAfter(now)) {
            soon = o;
            break;
          }
        }
        Widget action(IconData icon, Tone tone, String label, VoidCallback onTap) => Expanded(
              child: FlowCard(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                onTap: onTap,
                child: Column(children: [
                  LeadIcon(icon, tone: tone, size: 40),
                  const SizedBox(height: 8),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.ink)),
                ]),
              ),
            );
        return FlowList(top: 0, children: [
          // H6: buổi hẹn tự kiểm khi lịch mình đổi.
          for (final c in clashes.take(2))
            FlowCard(
              tone: Tone.alert,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LeadIcon(LucideIcons.calendarSync, tone: Tone.alert, background: p.surface, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Eyebrow('Buổi hẹn tự kiểm lại', tone: Tone.alert),
                    const SizedBox(height: 2),
                    Text('${c.a.event.title} (${whenLabel(c.a.start, now)}) trùng ${c.b.event.title.toLowerCase()}',
                        style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const Muted('Nhóm sẽ không thấy lý do.', size: 13),
                    const SizedBox(height: 8),
                    ToneButton(
                      label: 'Gửi mã xin dời',
                      icon: LucideIcons.send,
                      tone: Tone.alert,
                      small: true,
                      onPressed: () => showRescheduleSheet(context, c.a, data.myName),
                    ),
                  ]),
                ),
              ]),
            ),

          // N1: nhắc rủ hội lâu chưa gặp, kèm cảnh hội (càng lâu chưa gặp, mọi người đứng càng xa).
          for (final n in nudges.take(1))
            FlowCard(
              tone: Tone.group,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: GroupSceneArt(team: n.team, data: data, gapDays: n.gapDays, thresholdDays: n.thresholdDays),
                ),
                const SizedBox(height: 12),
                GhimSays(
                  mood: GhimMood.wink,
                  size: 44,
                  text: '${n.team.name} đã ${n.gapDays} ngày chưa gặp',
                  sub: 'Càng lâu chưa gặp, mọi người đứng càng xa. Gặp xong là đứng sát lại.',
                ),
                const SizedBox(height: 10),
                Row(children: [
                  ToneButton(
                    label: 'Hỏi giờ',
                    icon: LucideIcons.calendarPlus,
                    tone: Tone.group,
                    small: true,
                    onPressed: () =>
                        pushScreen(context, AskCreateScreen(teamId: n.team.id, title: 'Hội mình gặp nhau')),
                  ),
                  const SizedBox(width: 6),
                  TextButton(onPressed: () => snoozeNudge(ref, n.team.id), child: const Text('Để tuần sau')),
                ]),
              ]),
            ),

          // H7: nhắn nhanh cho buổi hẹn trong 24 giờ tới.
          if (soon != null) QuickMessageCard(meeting: soon),

          if (data.inboxInvites.isNotEmpty) ...[
            SectionHeader('Đang chờ bạn', count: data.inboxInvites.length, first: true),
            for (final code in data.inboxInvites) _InviteCard(code: code, from: data.settings['inbox_from']),
          ],
          const SizedBox(height: 6),
          Row(children: [
            action(LucideIcons.calendarPlus, Tone.group, 'Hỏi giờ', () => pushScreen(context, const AskCreateScreen())),
            const SizedBox(width: 8),
            action(LucideIcons.zap, Tone.deadline, 'Hỏi nhanh', () => pushScreen(context, const QuickAskScreen())),
            const SizedBox(width: 8),
            action(LucideIcons.layoutGrid, Tone.klass, 'Giờ rảnh', () => pushScreen(context, const MyCodeScreen())),
          ]),
          SectionHeader('Nhóm của bạn',
              count: data.teams.isEmpty ? null : data.teams.length,
              action: 'Tạo nhóm',
              onAction: () => createTeamDialog(context, ref)),
          if (data.teams.isEmpty)
            EmptyState(
              icon: LucideIcons.usersRound,
              tone: Tone.group,
              title: 'Chưa có nhóm',
              message: 'Tạo nhóm rồi gửi lời hỏi qua Zalo, hoặc quét mã nhóm của bạn. Không ai phải gửi lịch cho ai.',
              actions: [
                ToneButton(
                    label: 'Tạo nhóm', icon: LucideIcons.userPlus, onPressed: () => createTeamDialog(context, ref)),
                OutlinedButton.icon(
                    onPressed: () => scanAndHandle(context, ref),
                    icon: const Icon(LucideIcons.scanLine, size: 18),
                    label: const Text('Tạo nhóm từ QR')),
              ],
            )
          else
            for (final t in data.teams) _TeamCard(team: t, data: data),
          const SizedBox(height: 8),
          const NoteBox(
            icon: LucideIcons.eyeOff,
            child: Text('Máy mỗi người tự trả lời “được” hay “không”. Không ai thấy lịch của ai; '
                'chỉ những mã bạn chủ động gửi mới rời máy.'),
          ),
        ]);
      },
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.team, required this.data});
  final Team team;
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Occurrence? meet;
    for (final o in data.occurrences(now, addDays(now, 14))) {
      if (o.event.teamId == team.id && o.event.kind == EventKind.meeting && o.end.isAfter(now)) {
        meet = o;
        break;
      }
    }
    final withCode = team.members.where((m) => m.availabilityCode != null).length;
    final streak = data.meetStreak(team, now);
    final openAsks = team.asks.where((a) {
      final inv = AskProtocol.decodeInvite(a.code);
      return inv != null && inv.expires.isAfter(now);
    }).length;
    return FlowCard(
      onTap: () => pushScreen(context, TeamDetailScreen(teamId: team.id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          LeadIcon(teamIcon(team.kind), tone: teamTone(team.kind), size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                ),
                // Lửa hội cạnh tên nhóm, như streak giữa người với người của TikTok (N2).
                if (data.flag('streaks') && (streak.current > 0 || streak.best > 0)) ...[
                  const SizedBox(width: 6),
                  FlameChip(
                    data.meetFlame(team, now),
                    count: streak.current == 0 ? null : streak.current,
                    label: streak.current == 0 ? 'kỷ lục ${streak.best}' : 'tháng',
                  ),
                ],
              ]),
              Muted('${teamKindShort[team.kind] ?? ''} · ${team.members.length + 1} người', size: 13),
            ]),
          ),
          AvatarStack([data.myName, ...team.members.map((m) => m.name)], size: 28),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (meet != null)
            ToneChip('Hẹn ${whenInline(meet.start, now)}', icon: LucideIcons.calendarCheck, tone: Tone.group),
          if (openAsks > 0)
            ToneChip('$openAsks lời hỏi đang mở', icon: LucideIcons.messageCircleQuestion, tone: Tone.deadline),
          if (withCode > 0) ToneChip('$withCode/${team.members.length} chia sẻ giờ rảnh', icon: LucideIcons.layoutGrid),
          if (meet == null && openAsks == 0 && withCode == 0)
            ToneChip(team.members.isEmpty ? 'Chưa có thành viên' : 'Chỉ trả lời', icon: LucideIcons.eyeOff),
        ]),
      ]),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.code, this.from});
  final String code;
  final String? from;

  @override
  Widget build(BuildContext context) {
    final invite = AskProtocol.decodeInvite(code);
    if (invite == null) return const SizedBox.shrink();
    final who = (from == null || from!.isEmpty) ? 'Bạn cùng nhóm' : from!;
    final left = invite.expires.difference(DateTime.now());
    final what = invite.kind == 'swap' ? 'nhờ thay' : (invite.kind == 'quick' ? 'hỏi nhanh' : 'hỏi giờ');
    return FlowCard(
      tone: Tone.group,
      onTap: () => pushScreen(context, AskAnswerScreen(invite: invite, from: who)),
      child: Row(children: [
        LetterAvatar(who, tone: Tone.group, size: 40, solid: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$who $what: ${invite.title}', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            Muted(
                '${invite.slots.length} khung${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn kèo'} · '
                '${left.isNegative ? 'đã hết hạn' : 'hết hạn ${untilText(left.inMinutes).replaceFirst('còn ', 'sau ')}'}',
                size: 13),
          ]),
        ),
        const ToneChip('Trả lời', tone: Tone.group, solid: true),
      ]),
    );
  }
}

Future<void> createTeamDialog(BuildContext context, WidgetRef ref) async {
  final name = TextEditingController();
  var kind = 'group';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Tạo nhóm'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tên nhóm', hintText: 'Ví dụ: Nhóm đồ án')),
          const SizedBox(height: 14),
          RadioGroup<String>(
            groupValue: kind,
            onChanged: (v) => setState(() => kind = v ?? kind),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in teamKindLabels.entries)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: e.key,
                  title: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tạo')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final repo = await ref.read(repoProvider.future);
  await repo.insertTeam(newId(), name.text.trim(), kind: kind);
  ref.invalidate(appDataProvider);
}

/// Mở camera / ảnh / dán mã rồi xử lý.
Future<void> scanAndHandle(BuildContext context, WidgetRef ref) async {
  final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const QrScanScreen()));
  if (code != null && context.mounted) await handleScannedCode(context, ref, code);
}

/// Trả lời Hỏi giờ: mở lời hỏi đang chờ, hoặc quét mã nếu chưa có.
Future<void> openInbox(BuildContext context, WidgetRef ref) async {
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final invites = data.inboxInvites.map(AskProtocol.decodeInvite).whereType<AskInvite>().toList();
  if (invites.isEmpty) {
    await scanAndHandle(context, ref);
    return;
  }
  await pushScreen(context, AskAnswerScreen(invite: invites.first, from: data.settings['inbox_from']));
}

Future<void> _addToInbox(WidgetRef ref, String code) async {
  final repo = await ref.read(repoProvider.future);
  final data = await ref.read(appDataProvider.future);
  final list = data.inboxInvites.where((c) => c != code).toList()..insert(0, code.trim());
  await repo.setSetting('inbox_invites', list.take(10).join('\n'));
  ref.invalidate(appDataProvider);
}

/// Bỏ lời hỏi khỏi "Đang chờ bạn" sau khi đã trả lời.
Future<void> removeFromInbox(WidgetRef ref, String askId) async {
  final repo = await ref.read(repoProvider.future);
  final data = await ref.read(appDataProvider.future);
  final keep = data.inboxInvites.where((c) => AskProtocol.decodeInvite(c)?.id != askId).toList();
  await repo.setSetting('inbox_invites', keep.join('\n'));
  ref.invalidate(appDataProvider);
}

/// Xử lý mọi loại mã MyFlow quét hoặc dán vào (mã có thể nằm giữa một tin Zalo).
Future<void> handleScannedCode(BuildContext context, WidgetRef ref, String code) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final repo = await ref.read(repoProvider.future);
  final issued = await repo.issuedCode(code.trim());
  if (issued != null && (issued['revoked'] as int? ?? 0) == 1) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Mã này đã bị thu hồi, hết hiệu lực. Hãy xin mã mới từ người gửi.')));
    return;
  }

  final invite = AskProtocol.decodeInvite(code);
  if (invite != null) {
    if (!invite.expires.isAfter(DateTime.now())) {
      messenger.showSnackBar(const SnackBar(content: Text('Mã mời đã hết hạn. Nhờ người hỏi tạo lại.')));
      return;
    }
    final mine = await repo.getAsk(invite.id);
    if (mine != null) {
      messenger.showSnackBar(const SnackBar(content: Text('Đây là lời hỏi do chính bạn tạo.')));
      return;
    }
    await _addToInbox(ref, AskProtocol.extractCodes(code, AskProtocol.invitePrefix).firstOrNull ?? code);
    navigator.push(MaterialPageRoute(builder: (_) => AskAnswerScreen(invite: invite)));
    return;
  }

  final replies = AskProtocol.extractCodes(code, AskProtocol.replyPrefix);
  if (replies.isNotEmpty) {
    var ok = 0;
    String? askId;
    for (final rc in replies) {
      final reply = AskProtocol.decodeReply(rc);
      if (reply == null) continue;
      final ask = await repo.getAsk(reply.askId);
      if (ask == null) continue;
      await repo
          .upsertReply(ReplyRecord(id: newId(), askId: ask.id, name: reply.name, code: rc, receivedAt: DateTime.now()));
      ref.invalidate(repliesProvider(ask.id));
      askId = ask.id;
      ok++;
    }
    messenger.showSnackBar(SnackBar(
        content: Text(ok == 0
            ? 'Câu trả lời này không thuộc lời hỏi nào trên máy bạn'
            : (ok == 1 ? 'Đã nhận câu trả lời.' : 'Đã nhận $ok câu trả lời.'))));
    if (askId != null) ref.invalidate(appDataProvider);
    return;
  }

  final resched = AskProtocol.decodeReschedule(code);
  if (resched != null) {
    if (!context.mounted) return;
    final data = await ref.read(appDataProvider.future);
    String? teamId;
    for (final e in data.events) {
      if (e.kind == EventKind.meeting && e.title == resched.title && e.start == resched.start) teamId = e.teamId;
    }
    if (!context.mounted) return;
    final again = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(LucideIcons.calendarSync),
        title: Text('${resched.name} xin dời buổi'),
        content: Text('“${resched.title}” ${weekdayName(resched.start)} ${dm(resched.start)}, ${hm(resched.start)}.\n'
            'Mã không kèm lý do. Hỏi lại giờ khác cho cả nhóm?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hỏi giờ lại')),
        ],
      ),
    );
    if (again == true) {
      navigator.push(MaterialPageRoute(builder: (_) => AskCreateScreen(teamId: teamId, title: resched.title)));
    }
    return;
  }

  final week = AvailabilityCodec.decode(code);
  if (week != null) {
    if (!week.expires.isAfter(DateTime.now())) {
      messenger.showSnackBar(const SnackBar(content: Text('Mã giờ rảnh này đã hết hạn. Nhờ bạn gửi mã tuần mới.')));
      return;
    }
    final data = await ref.read(appDataProvider.future);
    if (data.teams.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Tạo nhóm trước rồi quét mã giờ rảnh')));
      return;
    }
    if (!context.mounted) return;
    final result = await _askMemberInfo(context, data.teams);
    if (result == null) return;
    final t = data.team(result.key);
    final existing = t?.members.where((m) => m.name.toLowerCase() == result.value.toLowerCase()).firstOrNull;
    await repo.upsertMember(Member(
      id: existing?.id ?? newId(),
      teamId: result.key,
      name: result.value,
      shareLevel: week.level == 1 ? 'busy' : 'blur${week.level - 1}',
      installed: true,
      availabilityCode: AvailabilityCodec.extract(code),
    ));
    ref.invalidate(appDataProvider);
    messenger.showSnackBar(SnackBar(content: Text('Đã thêm giờ rảnh tuần này của ${result.value}')));
    return;
  }

  messenger.showSnackBar(const SnackBar(content: Text('Mã không hợp lệ hoặc đã hỏng')));
}

Future<MapEntry<String, String>?> _askMemberInfo(BuildContext context, List<Team> teams) {
  final name = TextEditingController();
  var teamId = teams.first.id;
  return showDialog<MapEntry<String, String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Mã giờ rảnh của ai?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: teamId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nhóm'),
            items: teams.map((t) => DropdownMenuItem(value: t.id, child: Text(t.name))).toList(),
            onChanged: (v) => setState(() => teamId = v ?? teamId),
          ),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên thành viên')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, MapEntry(teamId, name.text.trim().isEmpty ? 'Thành viên' : name.text.trim())),
            child: const Text('Thêm'),
          ),
        ],
      ),
    ),
  );
}

/// Nhân vật của một thành viên: dùng byte nhân vật bạn đó gửi kèm mã trả lời nếu có; không thì suy từ tên
/// (chỉ để minh hoạ, không tiết lộ gì về lịch).
(String, int) memberAvatar(String name) {
  var h = 7;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return (const ['cat', 'dog', 'person'][h % 3], (h ~/ 3) % hoodColors.length);
}

/// Cảnh hội (N1, mục 10L): khoảng cách giữa hai nhân vật cạnh nhau δ = δmin + (δmax − δmin)·min(1, gap/T).
class GroupSceneArt extends StatelessWidget {
  const GroupSceneArt(
      {super.key, required this.team, required this.data, required this.gapDays, this.thresholdDays = 30});
  final Team team;
  final AppData data;
  final int gapDays;
  final int thresholdDays;

  @override
  Widget build(BuildContext context) {
    final r = (gapDays / (thresholdDays <= 0 ? 30 : thresholdDays)).clamp(0.0, 1.0);
    final gap = 26 + (78 - 26) * r;
    final pose = gapDays == 0 ? Pose.cheers : Pose.stand;
    final members = <(String, int, Pose)>[
      (data.avatarSpecies, data.avatarColor, pose),
      for (final m in team.members.take(3)) (memberAvatar(m.name).$1, memberAvatar(m.name).$2, pose),
    ];
    return SceneArt(
      sceneSvg(
        mood: SceneMood.normal,
        bg: gapDays == 0 ? SceneBg.cafe : SceneBg.city,
        species: data.avatarSpecies,
        color: data.avatarColor,
        ghim: false,
        members: members,
        gap: gap,
      ),
      label: 'Cảnh hội: $gapDays ngày chưa gặp',
    );
  }
}
