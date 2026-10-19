import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/heatmap.dart';
import 'ask_create_screen.dart';
import 'ask_result_screen.dart';
import 'my_code_screen.dart';

const Map<String, String> shareLevelLabels = {
  'answer': 'Chỉ trả lời được/không',
  'busy': 'Bận/rảnh',
  'blur1': 'Bận/rảnh làm mờ 1 giờ',
  'blur2': 'Bận/rảnh làm mờ 2 giờ',
};

/// Chi tiết nhóm: thành viên, bản đồ giờ rảnh (C4), lời hỏi (C1–C5).
class TeamDetailScreen extends ConsumerWidget {
  const TeamDetailScreen({super.key, required this.teamId});
  final String teamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (data) {
        final team = data.team(teamId);
        if (team == null) return const Scaffold(body: Center(child: Text('Nhóm không còn tồn tại')));
        final monday = startOfWeek(DateTime.now());
        final mine = AvailabilityCodec.busyBits(
            data.occurrences(monday, DateTime(monday.year, monday.month, monday.day + 7)).map((o) => o.range).toList(),
            monday);
        final bitsList = <List<bool>>[mine];
        for (final m in team.members) {
          final code = m.availabilityCode;
          if (code == null) continue;
          final w = AvailabilityCodec.decode(code);
          if (w != null && sameDay(w.weekStart, monday)) bitsList.add(w.busy);
        }
        final heat = AvailabilityCodec.heat(bitsList);
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(title: Text(team.name)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => AskCreateScreen(teamId: team.id, heat: heat, weekStart: monday))),
                    icon: const Icon(LucideIcons.vote),
                    label: const Text('Hỏi giờ'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyCodeScreen())),
                    icon: const Icon(LucideIcons.qrCode),
                    label: const Text('Mã lịch của tôi'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _addMember(context, ref, team.id),
                    icon: const Icon(LucideIcons.userPlus),
                    label: const Text('Thêm thành viên'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Bản đồ giờ rảnh tuần này', style: theme.textTheme.titleMedium),
              Text('Gồm bạn và ${bitsList.length - 1} thành viên đã gửi mã lịch. '
                  'Người chỉ trả lời được/không không xuất hiện ở đây.', style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              AvailabilityHeatmap(heat: heat),
              const SizedBox(height: 20),
              Text('Thành viên', style: theme.textTheme.titleMedium),
              for (final m in team.members)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(m.name.isEmpty ? '?' : m.name.substring(0, 1))),
                  title: Text(m.name),
                  subtitle: Text(shareLevelLabels[m.shareLevel] ?? m.shareLevel),
                  trailing: IconButton(
                    tooltip: 'Sửa hoặc xoá',
                    icon: const Icon(LucideIcons.ellipsisVertical),
                    onPressed: () => _editMember(context, ref, m),
                  ),
                ),
              const SizedBox(height: 20),
              Text('Lời hỏi', style: theme.textTheme.titleMedium),
              if (team.asks.isEmpty) const Text('Chưa có lời hỏi nào.'),
              for (final a in team.asks) _AskTile(ask: a),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addMember(BuildContext context, WidgetRef ref, String teamId) async {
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

  Future<void> _editMember(BuildContext context, WidgetRef ref, Member member) async {
    final name = TextEditingController(text: member.name);
    var level = member.shareLevel;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Sửa thành viên'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên')),
              DropdownButton<String>(
                value: shareLevelLabels.containsKey(level) ? level : 'answer',
                isExpanded: true,
                items: shareLevelLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => level = v ?? level),
              ),
            ],
          ),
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
}

class _AskTile extends StatelessWidget {
  const _AskTile({required this.ask});
  final AskRecord ask;

  @override
  Widget build(BuildContext context) {
    final invite = AskProtocol.decodeInvite(ask.code);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(LucideIcons.vote),
      title: Text(invite?.title ?? 'Lời hỏi'),
      subtitle: Text('${invite?.slots.length ?? 0} khung · tạo ${dm(ask.createdAt)}'),
      trailing: const Icon(LucideIcons.chevronRight),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AskResultScreen(askId: ask.id))),
    );
  }
}
