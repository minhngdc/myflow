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

IconData teamIcon(String kind) => switch (kind) {
      'class' => LucideIcons.graduationCap,
      'work' => LucideIcons.coffee,
      _ => LucideIcons.users,
    };

Tone teamTone(String kind) => switch (kind) {
      'class' => Tone.klass,
      'work' => Tone.shift,
      _ => Tone.group,
    };

/// Danh sách nhóm (màn 12). Không có chat, không có lịch dùng chung: chỉ Hỏi giờ, giờ rảnh, đổi ca.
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
        return FlowList(children: [
          for (final c in clashes.take(2))
            FlowCard(
              tone: Tone.alert,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Eyebrow('Buổi hẹn tự kiểm lại · C8', icon: LucideIcons.calendarSync, tone: Tone.alert),
                const SizedBox(height: 6),
                Text(
                    '${c.a.event.title} ${weekdayName(c.a.start)} ${dm(c.a.start)}, ${hm(c.a.start)} trùng ${c.b.event.title.toLowerCase()} mới',
                    style: context.text.titleMedium),
                Muted('${c.b.event.title} ${hm(c.b.start)}–${hm(c.b.end)}. Nhóm sẽ không thấy lý do.'),
                const SizedBox(height: 10),
                ToneButton(
                  label: 'Gửi mã xin dời',
                  icon: LucideIcons.send,
                  tone: Tone.alert,
                  small: true,
                  onPressed: () => showRescheduleSheet(context, c.a, data.myName),
                ),
              ]),
            ),
          if (data.inboxInvites.isNotEmpty) ...[
            const SectionHeader('Đang chờ bạn', first: true),
            for (final code in data.inboxInvites) _InviteCard(code: code, from: data.settings['inbox_from']),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              PillButton(
                  label: 'Hỏi giờ',
                  icon: LucideIcons.vote,
                  onTap: () => pushScreen(context, const AskCreateScreen())),
              const SizedBox(width: 8),
              PillButton(
                  label: 'Hỏi nhanh',
                  icon: LucideIcons.zap,
                  onTap: () => pushScreen(context, const QuickAskScreen())),
              const SizedBox(width: 8),
              PillButton(
                  label: 'Nhờ đổi ca', icon: LucideIcons.arrowLeftRight, onTap: () => pushScreen(context, const SwapScreen())),
              const SizedBox(width: 8),
              PillButton(
                  label: 'Giờ rảnh', icon: LucideIcons.layoutGrid, onTap: () => pushScreen(context, const MyCodeScreen())),
              const SizedBox(width: 8),
              PillButton(label: 'Quét mã', icon: LucideIcons.scanLine, onTap: () => scanAndHandle(context, ref)),
            ]),
          ),
          SectionHeader('Nhóm của bạn', action: 'Tạo nhóm', onAction: () => createTeamDialog(context, ref)),
          if (data.teams.isEmpty)
            EmptyState(
              icon: LucideIcons.users,
              title: 'Chưa có nhóm',
              message: 'Tạo nhóm rồi gửi lời Hỏi giờ qua Zalo. Không ai phải gửi lịch cho ai.',
              actions: [
                ToneButton(
                    label: 'Tạo nhóm', icon: LucideIcons.userPlus, onPressed: () => createTeamDialog(context, ref)),
                OutlinedButton.icon(
                    onPressed: () => scanAndHandle(context, ref),
                    icon: const Icon(LucideIcons.scanLine),
                    label: const Text('Quét mã')),
              ],
            )
          else
            ListGroup(children: [for (final t in data.teams) _TeamRow(team: t, data: data)]),
          const SizedBox(height: 12),
          NoteBox.text(
            'Không có chat, không có lịch dùng chung. Máy mỗi người tự trả lời “được/không”; '
            'chỉ những mã bạn chủ động gửi mới rời máy.',
            icon: LucideIcons.eyeOff,
          ),
        ]);
      },
    );
  }
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({required this.team, required this.data});
  final Team team;
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Occurrence? meet;
    for (final o in data.occurrences(now, addDays(now, 14))) {
      if (o.event.teamId == team.id && o.event.kind == EventKind.meeting) {
        meet = o;
        break;
      }
    }
    final levels = team.members.map((m) => m.shareLevel).toSet();
    final level = team.kind == 'class'
        ? 'Chỉ trả lời · ẩn danh bắt buộc'
        : (levels.length == 1 ? shareLevelLabels[levels.first] ?? '' : 'nhiều mức chia sẻ');
    return ListRow(
      lead: LeadIcon(teamIcon(team.kind), tone: teamTone(team.kind)),
      title: team.name,
      subtitle: [
        '${team.members.length + 1} người',
        level,
        if (meet != null) 'họp ${weekdayName(meet.start).replaceFirst('Thứ ', 'T')} ${hm(meet.start)}',
      ].where((s) => s.isNotEmpty).join(' · '),
      trailing: team.members.isEmpty
          ? null
          : DotRow(
              names: [data.myName, ...team.members.take(2).map((m) => m.name)],
              yes: [true, ...team.members.take(2).map((m) => m.availabilityCode != null)],
            ),
      onTap: () => pushScreen(context, TeamDetailScreen(teamId: team.id)),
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
    final what = invite.kind == 'swap' ? 'nhờ thay ca' : (invite.kind == 'quick' ? 'hỏi nhanh' : 'hỏi giờ');
    return FlowCard(
      tone: Tone.group,
      onTap: () => pushScreen(context, AskAnswerScreen(invite: invite, from: who)),
      child: Row(children: [
        LetterAvatar(who, tone: Tone.group),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$who $what: ${invite.title}', style: context.text.titleMedium),
            Muted(
                '${invite.slots.length} khung${invite.options.isEmpty ? '' : ' · ${invite.options.length} lựa chọn kèo'} · '
                '${left.isNegative ? 'đã hết hạn' : 'hết hạn sau ${spanText(left.inMinutes)}'}'),
          ]),
        ),
        const Icon(LucideIcons.chevronRight),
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
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tên nhóm', hintText: 'Ví dụ: Nhóm đồ án')),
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

/// "Trả lời Hỏi giờ": mở lời hỏi đang chờ, hoặc quét mã nếu chưa có.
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
            'Mã không kèm lý do. Bạn có muốn hỏi giờ mới không?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hỏi giờ mới')),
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
      messenger.showSnackBar(const SnackBar(content: Text('Mã lịch đã hết hạn.')));
      return;
    }
    final data = await ref.read(appDataProvider.future);
    if (data.teams.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Tạo nhóm trước rồi quét mã lịch')));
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
      availabilityCode:
          AvailabilityCodec.prefix + code.split(AvailabilityCodec.prefix).last.trim().split(RegExp(r'\s')).first,
    ));
    ref.invalidate(appDataProvider);
    messenger.showSnackBar(SnackBar(content: Text('Đã thêm mã lịch của ${result.value}')));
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
        title: const Text('Mã lịch của ai?'),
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
