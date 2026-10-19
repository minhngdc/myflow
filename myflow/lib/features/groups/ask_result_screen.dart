import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../services/device_calendar_service.dart';
import '../../state/providers.dart';
import 'groups_screen.dart';
import 'qr_scan_screen.dart';

/// Kết quả Hỏi giờ (C2, C5): đếm theo khung, có tên hoặc ẩn danh; chốt thành buổi hẹn.
class AskResultScreen extends ConsumerWidget {
  const AskResultScreen({super.key, required this.askId});
  final String askId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(appDataProvider);
    final repliesAsync = ref.watch(repliesProvider(askId));
    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả Hỏi giờ')),
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          AskRecord? ask;
          Team? team;
          for (final t in data.teams) {
            for (final a in t.asks) {
              if (a.id == askId) {
                ask = a;
                team = t;
              }
            }
          }
          final askRecord = ask;
          final teamRecord = team;
          if (askRecord == null || teamRecord == null) return const Center(child: Text('Không tìm thấy lời hỏi'));
          final invite = AskProtocol.decodeInvite(askRecord.code);
          if (invite == null) return const Center(child: Text('Mã lời hỏi bị hỏng'));
          final records = repliesAsync.when(
            data: (r) => r,
            loading: () => const <ReplyRecord>[],
            error: (e, st) => const <ReplyRecord>[],
          );
          final replies = records
              .map((r) => AskProtocol.decodeReply(r.code))
              .whereType<AskReply>()
              .toList();
          final tally = AskProtocol.tally(invite, replies);
          final theme = Theme.of(context);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(invite.title, style: theme.textTheme.titleLarge),
              Text('${tally.total} người đã trả lời${invite.anonymous ? ' · ẩn danh' : ''}'),
              const SizedBox(height: 12),
              for (var i = 0; i < invite.slots.length; i++)
                Card(
                  color: i == tally.best ? FlowColors.group.withValues(alpha: 0.12) : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${weekdayName(invite.slots[i].start)} ${dm(invite.slots[i].start)} · '
                            '${hm(invite.slots[i].start)}–${hm(invite.slots[i].end)}',
                            style: theme.textTheme.titleSmall),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: tally.total == 0 ? 0 : tally.slotCounts[i] / tally.total,
                          color: FlowColors.group,
                        ),
                        const SizedBox(height: 4),
                        Text(invite.anonymous
                            ? '${tally.slotCounts[i]} người được'
                            : '${tally.slotCounts[i]} người được: ${tally.slotNames[i].join(', ')}'),
                      ],
                    ),
                  ),
                ),
              if (invite.options.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Kèo', style: theme.textTheme.titleSmall),
                for (var i = 0; i < invite.options.length; i++) Text('${invite.options[i]}: ${tally.optionCounts[i]}'),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final code = await Navigator.push<String>(
                          context, MaterialPageRoute(builder: (_) => const QrScanScreen()));
                      if (code != null && context.mounted) await handleScannedCode(context, ref, code);
                    },
                    icon: const Icon(LucideIcons.scanLine),
                    label: const Text('Thêm câu trả lời'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _sampleReplies(ref, teamRecord, invite),
                    icon: const Icon(LucideIcons.flaskConical),
                    label: const Text('Thành viên mẫu trả lời'),
                  ),
                  FilledButton.icon(
                    onPressed: tally.best < 0 ? null : () => _lock(context, ref, teamRecord, invite, tally.best),
                    icon: const Icon(LucideIcons.calendarCheck),
                    label: const Text('Chốt khung đông nhất'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  /// Demo: thành viên mẫu có mã lịch thì tự trả lời từ mã đó (không cần máy thứ hai).
  Future<void> _sampleReplies(WidgetRef ref, Team team, AskInvite invite) async {
    final repo = await ref.read(repoProvider.future);
    for (final m in team.members) {
      final code = m.availabilityCode;
      if (code == null) continue;
      final w = AvailabilityCodec.decode(code);
      if (w == null) continue;
      final reply = AskReply(askId: invite.id, name: m.name, slotYes: invite.slots.map(w.isFree).toList());
      await repo.upsertReply(ReplyRecord(
        id: newId(),
        askId: invite.id,
        name: m.name,
        code: AskProtocol.encodeReply(reply),
        receivedAt: DateTime.now(),
      ));
    }
    ref.invalidate(repliesProvider(invite.id));
  }

  Future<void> _lock(BuildContext context, WidgetRef ref, Team team, AskInvite invite, int best) async {
    final messenger = ScaffoldMessenger.of(context);
    final slot = invite.slots[best];
    final writeToDevice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chốt lịch hẹn'),
        content: const Text('Luôn ghi vào lịch MyFlow. Bạn có muốn ghi thêm vào lịch điện thoại không?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Chỉ MyFlow')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ghi cả lịch điện thoại')),
        ],
      ),
    );
    if (writeToDevice == null) return;
    final repo = await ref.read(repoProvider.future);
    await repo.insertEvent(CalEvent(
      id: newId(),
      kind: EventKind.meeting,
      title: invite.title,
      start: slot.start,
      end: slot.end,
      teamId: team.id,
    ));
    var deviceSaved = false;
    if (writeToDevice) {
      deviceSaved = await DeviceCalendarService().addToFirstWritable(
        invite.title,
        slot.start,
        slot.end,
      );
    }
    ref.invalidate(appDataProvider);
    final msg = 'MyFlow: nhóm ${team.name} đã chốt “${invite.title}” vào '
        '${weekdayName(slot.start)} ${dm(slot.start)}, ${hm(slot.start)}–${hm(slot.end)}. '
        'Mọi người vui lòng xác nhận tham gia.';
    await Clipboard.setData(ClipboardData(text: msg));
    messenger.showSnackBar(SnackBar(
      content: Text(deviceSaved
          ? 'Đã thêm vào MyFlow, lịch điện thoại và chép tin mời Zalo.'
          : 'Đã thêm vào MyFlow và chép tin mời Zalo.'),
    ));
  }
}
