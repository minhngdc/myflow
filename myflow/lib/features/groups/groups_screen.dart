import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import 'ask_answer_screen.dart';
import 'qr_scan_screen.dart';
import 'team_detail_screen.dart';

/// Danh sách nhóm (màn 12). Mã quét được tự nhận loại: lời hỏi, câu trả lời, mã lịch.
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (data) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _createTeam(context, ref),
                icon: const Icon(LucideIcons.userPlus),
                label: const Text('Tạo nhóm'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final code = await Navigator.push<String>(
                      context, MaterialPageRoute(builder: (_) => const QrScanScreen()));
                  if (code != null && context.mounted) await handleScannedCode(context, ref, code);
                },
                icon: const Icon(LucideIcons.scanLine),
                label: const Text('Quét mã'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (data.teams.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Chưa có nhóm. Tạo nhóm rồi gửi lời Hỏi giờ qua Zalo.'),
            ),
          for (final t in data.teams)
            Card(
              child: ListTile(
                leading: const Icon(LucideIcons.users),
                title: Text(t.name),
                subtitle: Text('${t.members.length} thành viên · ${t.asks.length} lời hỏi'),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TeamDetailScreen(teamId: t.id))),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _createTeam(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tạo nhóm'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(hintText: 'Ví dụ: Nhóm đồ án')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, name.text.trim()), child: const Text('Tạo')),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    final repo = await ref.read(repoProvider.future);
    await repo.insertTeam(newId(), value);
    ref.invalidate(appDataProvider);
  }
}

/// Xử lý mọi loại mã MyFlow quét hoặc dán vào.
Future<void> handleScannedCode(BuildContext context, WidgetRef ref, String code) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final repo = await ref.read(repoProvider.future);
  final issued = await repo.issuedCode(code.trim());
  if (issued != null && (issued['revoked'] as int? ?? 0) == 1) {
    messenger.showSnackBar(const SnackBar(content: Text('Mã này đã bị thu hồi. Hãy xin mã mới từ người gửi.')));
    return;
  }

  final invite = AskProtocol.decodeInvite(code);
  if (invite != null) {
    if (!invite.expires.isAfter(DateTime.now())) {
      messenger.showSnackBar(const SnackBar(content: Text('Mã mời đã hết hạn.')));
      return;
    }
    navigator.push(MaterialPageRoute(builder: (_) => AskAnswerScreen(invite: invite)));
    return;
  }

  final reply = AskProtocol.decodeReply(code);
  if (reply != null) {
    final ask = await repo.getAsk(reply.askId);
    if (ask == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Câu trả lời này không thuộc lời hỏi nào trên máy bạn')));
      return;
    }
    await repo.upsertReply(ReplyRecord(id: newId(), askId: ask.id, name: reply.name, code: code, receivedAt: DateTime.now()));
    ref.invalidate(repliesProvider(ask.id));
    messenger.showSnackBar(const SnackBar(content: Text('Đã nhận câu trả lời.')));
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
    await repo.upsertMember(Member(
      id: newId(),
      teamId: result.key,
      name: result.value,
      shareLevel: week.level == 1 ? 'busy' : 'blur${week.level - 1}',
      availabilityCode: code.trim(),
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
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              value: teamId,
              isExpanded: true,
              items: teams.map((t) => DropdownMenuItem(value: t.id, child: Text(t.name))).toList(),
              onChanged: (v) => setState(() => teamId = v ?? teamId),
            ),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên thành viên')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, MapEntry(teamId, name.text.trim().isEmpty ? 'Thành viên' : name.text.trim())),
            child: const Text('Thêm'),
          ),
        ],
      ),
    ),
  );
}
