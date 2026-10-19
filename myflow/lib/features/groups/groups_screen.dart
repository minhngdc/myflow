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
import '../../state/providers.dart';
import '../widgets/ui.dart';
import 'ask_answer_screen.dart';
import 'ask_create_screen.dart';
import 'my_code_screen.dart';
import 'qr_scan_screen.dart';
import 'quick_ask_screen.dart';
import 'reschedule_sheet.dart';
import 'swap_screen.dart';
import 'team_detail_screen.dart';

const Map<String, String> teamKindLabels = {
  'group': 'Nhóm bạn, nhóm bài',
  'class': 'Cả lớp (chỉ đếm, ẩn danh)',
  'work': 'Chỗ làm theo ca',
};

const Map<String, String> teamKindShort = {'group': 'Nhóm bạn', 'class': 'Cả lớp', 'work': 'Chỗ làm'};

IconData teamIcon(String kind) => switch (kind) {
      'class' => LucideIcons.graduationCap,
      'work' => LucideIcons.coffee,
      _ => LucideIcons.usersRound,
    };

Tone teamTone(String kind) => switch (kind) {
      'class' => Tone.klass,
      'work' => Tone.shift,
      _ => Tone.group,
    };

/// Bảng hành động của nút "+" ở tab Nhóm.
Future<void> showGroupActions(BuildContext context, WidgetRef ref) async {
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final hasWork = data.teams.any((t) => t.kind == 'work');
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      Widget item(IconData icon, Tone tone, String title, String sub, VoidCallback onTap) => ListRow(
            lead: LeadIcon(icon, tone: tone),
            title: title,
            subtitle: sub,
            chevron: true,
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text('Hẹn với nhóm', style: ctx.text.titleLarge),
            ),
            ListGroup(inset: 66, children: [
              item(LucideIcons.calendarPlus, Tone.group, 'Hẹn nhóm', 'App gợi ý giờ hợp lý, mỗi người tự trả lời',
                  () => pushScreen(context, const AskCreateScreen())),
              item(LucideIcons.zap, Tone.deadline, 'Hỏi nhanh', '“Ai rảnh tối nay?”, “Ăn trưa mai?”',
                  () => pushScreen(context, const QuickAskScreen())),
              if (hasWork)
                item(LucideIcons.arrowLeftRight, Tone.shift, 'Nhờ đổi ca', 'Máy đồng nghiệp tự xét ai nhận được',
                    () => pushScreen(context, const SwapScreen())),
              item(LucideIcons.scanLine, Tone.klass, 'Quét mã', 'Lời mời, câu trả lời hoặc mã giờ rảnh',
                  () => scanAndHandle(context, ref)),
              item(LucideIcons.userPlus, Tone.neutral, 'Tạo nhóm mới', 'Nhóm bạn, cả lớp hoặc chỗ làm',
                  () => createTeamDialog(context, ref)),
            ]),
          ]),
        ),
      );
    },
  );
}

/// Danh sách nhóm (màn 12). Không có chat, không có lịch dùng chung: chỉ hẹn giờ, giờ rảnh, đổi ca.
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e),
      data: (data) {
        final now = DateTime.now();
        final clashes = ConflictDetector.meetingClashes(data.occurrences(now, addDays(dateOnly(now), 14)));
        final hasWork = data.teams.any((t) => t.kind == 'work');
        Widget action(IconData icon, Tone tone, String label, VoidCallback onTap) => Expanded(
              child: FlowCard(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                onTap: onTap,
                child: Column(children: [
                  LeadIcon(icon, tone: tone, size: 40),
                  const SizedBox(height: 8),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.flow.ink)),
                ]),
              ),
            );
        return FlowList(top: 0, children: [
          for (final c in clashes.take(2))
            FlowCard(
              tone: Tone.alert,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LeadIcon(LucideIcons.calendarSync, tone: Tone.alert, background: context.flow.surface, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c.a.event.title} trùng ${c.b.event.title.toLowerCase()}',
                        style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Muted('${whenLabel(c.a.start, now)}. Gửi lời xin dời, nhóm không thấy lý do.', size: 13),
                    const SizedBox(height: 8),
                    ToneButton(
                      label: 'Xin dời buổi này',
                      icon: LucideIcons.send,
                      tone: Tone.alert,
                      small: true,
                      onPressed: () => showRescheduleSheet(context, c.a, data.myName),
                    ),
                  ]),
                ),
              ]),
            ),
          if (data.inboxInvites.isNotEmpty) ...[
            SectionHeader('Đang chờ bạn trả lời', count: data.inboxInvites.length, first: true),
            for (final code in data.inboxInvites) _InviteCard(code: code, from: data.settings['inbox_from']),
          ],
          const SizedBox(height: 6),
          Row(children: [
            action(
                LucideIcons.calendarPlus, Tone.group, 'Hẹn nhóm', () => pushScreen(context, const AskCreateScreen())),
            const SizedBox(width: 8),
            action(LucideIcons.zap, Tone.deadline, 'Hỏi nhanh', () => pushScreen(context, const QuickAskScreen())),
            const SizedBox(width: 8),
            if (hasWork) ...[
              action(LucideIcons.arrowLeftRight, Tone.shift, 'Đổi ca', () => pushScreen(context, const SwapScreen())),
              const SizedBox(width: 8),
            ],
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
              message: 'Tạo nhóm rồi gửi lời hẹn qua Zalo. Không ai phải gửi lịch cho ai.',
              actions: [
                ToneButton(
                    label: 'Tạo nhóm', icon: LucideIcons.userPlus, onPressed: () => createTeamDialog(context, ref)),
                OutlinedButton.icon(
                    onPressed: () => scanAndHandle(context, ref),
                    icon: const Icon(LucideIcons.scanLine, size: 18),
                    label: const Text('Quét mã')),
              ],
            )
          else
            for (final t in data.teams) _TeamCard(team: t, data: data),
          const SizedBox(height: 8),
          const NoteBox(
            icon: LucideIcons.eyeOff,
            child: Text('Máy mỗi người tự trả lời “được” hay “không”. Không ai thấy lịch của ai, '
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
    final p = context.flow;
    final now = DateTime.now();
    Occurrence? meet;
    for (final o in data.occurrences(now, addDays(now, 14))) {
      if (o.event.teamId == team.id && o.event.kind == EventKind.meeting && o.end.isAfter(now)) {
        meet = o;
        break;
      }
    }
    final withCode = team.members.where((m) => m.availabilityCode != null).length;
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
              Text(team.name, style: context.text.titleMedium),
              Muted('${teamKindShort[team.kind] ?? ''} · ${team.members.length + 1} người', size: 13),
            ]),
          ),
          AvatarStack([data.myName, ...team.members.map((m) => m.name)], size: 28),
        ]),
        if (meet != null || openAsks > 0 || (team.kind != 'class' && withCode > 0)) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (meet != null)
              ToneChip('Hẹn ${whenLabel(meet.start, now).toLowerCase()}',
                  icon: LucideIcons.calendarCheck, tone: Tone.group),
            if (openAsks > 0)
              ToneChip('$openAsks lời hẹn đang mở', icon: LucideIcons.messageCircleQuestion, tone: Tone.deadline),
            if (team.kind != 'class' && withCode > 0)
              ToneChip('$withCode/${team.members.length} đã chia sẻ giờ rảnh', icon: LucideIcons.layoutGrid),
          ]),
        ],
        if (team.kind == 'class')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(LucideIcons.eyeOff, size: 14, color: p.ink3),
              const SizedBox(width: 6),
              const Expanded(child: Muted('Cả lớp: chỉ đếm số người, luôn ẩn danh', size: 12.5)),
            ]),
          ),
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
    final what = invite.kind == 'swap' ? 'nhờ thay ca' : (invite.kind == 'quick' ? 'hỏi nhanh' : 'rủ hẹn');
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
                '${invite.slots.length} khung giờ${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn'} · '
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

/// Trả lời lời hẹn: mở lời hẹn đang chờ, hoặc quét mã nếu chưa có.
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
      messenger.showSnackBar(const SnackBar(content: Text('Đây là lời hẹn do chính bạn tạo.')));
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
            ? 'Câu trả lời này không thuộc lời hẹn nào trên máy bạn'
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
            'Mã không kèm lý do. Hẹn lại giờ khác cho cả nhóm?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hẹn lại')),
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
