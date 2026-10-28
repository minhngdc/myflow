import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../widgets/phone_calendar_write.dart';
import '../widgets/ui.dart';
import 'groups_screen.dart';

/// Kết quả Hỏi giờ (C2, C5): đếm theo khung, có tên hoặc ẩn danh; chốt thành buổi hẹn.
/// a_{m,i} = 1[s_i ∩ B_m = ∅], c_i = Σ_m a_{m,i}, s* = argmax c_i (hoà → khung sớm hơn).
class AskResultScreen extends ConsumerStatefulWidget {
  const AskResultScreen({super.key, required this.askId});
  final String askId;

  @override
  ConsumerState<AskResultScreen> createState() => _AskResultScreenState();
}

class _AskResultScreenState extends ConsumerState<AskResultScreen> {
  bool _hideNames = false;

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(appDataProvider);
    final repliesAsync = ref.watch(repliesProvider(widget.askId));
    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả Hỏi giờ')),
      body: dataAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          AskRecord? ask;
          Team? team;
          for (final t in data.teams) {
            for (final a in t.asks) {
              if (a.id == widget.askId) {
                ask = a;
                team = t;
              }
            }
          }
          if (ask == null || team == null) {
<<<<<<< Updated upstream
            return const EmptyState(icon: LucideIcons.searchX, title: 'Không tìm thấy lời hỏi');
          }
          final invite = AskProtocol.decodeInvite(ask.code);
          if (invite == null || invite.slots.isEmpty) {
            return const EmptyState(icon: LucideIcons.circleAlert, title: 'Mã lời hỏi bị hỏng');
=======
            return const EmptyState(icon: AppIcons.searchX, title: 'Không tìm thấy lời hẹn');
          }
          final invite = AskProtocol.decodeInvite(ask.code);
          if (invite == null || invite.slots.isEmpty) {
            return const EmptyState(icon: AppIcons.circleAlert, title: 'Mã lời hẹn bị lỗi');
>>>>>>> Stashed changes
          }
          final records = repliesAsync.value ?? const <ReplyRecord>[];
          final replies = records.map((r) => AskProtocol.decodeReply(r.code)).whereType<AskReply>().toList();
          final isSwap = invite.kind == 'swap';
          // Người hỏi cũng là thành viên: máy mình tự trả lời từ lịch trên máy (trừ khi nhờ đổi ca).
          final mine = isSwap
              ? null
              : AskReply(
                  askId: invite.id,
                  name: data.myName,
                  slotYes: AskProtocol.autoAnswer(
                      invite,
                      data
                          .occurrences(
                              invite.slots.first.start.subtract(const Duration(hours: 1)), invite.slots.last.end)
                          .where((o) => !(o.event.teamId == team!.id && o.event.kind == EventKind.meeting))
                          .map((o) => o.range)
                          .toList()),
                );
          final all = [if (mine != null) mine, ...replies];
          final tally = AskProtocol.tally(invite, all);
          final anon = invite.anonymous || team.forceAnonymous || _hideNames;
          final expected = isSwap ? team.members.length : team.members.length + 1;
          final bestOpt = tally.optionCounts.isEmpty
              ? -1
              : tally.optionCounts.indexOf(tally.optionCounts.reduce((a, b) => a > b ? a : b));
          return FlowList(bottom: 32, children: [
            Row(children: [
<<<<<<< Updated upstream
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(invite.title, style: context.text.titleMedium),
                  Muted(
                      '${team.name} · ${tally.total}/$expected đã trả lời'
                      '${invite.expires.isBefore(DateTime.now()) ? ' · mã đã hết hạn' : ' · hết hạn ${hm(invite.expires)} ${dm(invite.expires)}'}',
                      size: 12),
                ]),
              ),
              if (!invite.anonymous && !team.forceAnonymous) ...[
                const Text('Ẩn danh', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Switch(value: _hideNames, onChanged: (v) => setState(() => _hideNames = v)),
              ] else
                const ToneChip('Ẩn danh', icon: LucideIcons.eyeOff),
=======
              Icon(AppIcons.eyeOff, size: 18, color: context.flow.ink2),
              const SizedBox(width: 8),
              const Expanded(child: Text('Ẩn tên, chỉ hiện số người', style: TextStyle(fontWeight: FontWeight.w700))),
              if (!invite.anonymous && !team.forceAnonymous)
                Switch(value: _hideNames, onChanged: (v) => setState(() => _hideNames = v))
              else
                const ToneChip('Bắt buộc', tone: Tone.neutral),
>>>>>>> Stashed changes
            ]),
            const SizedBox(height: 10),
            for (var i = 0; i < invite.slots.length; i++)
              _slotCard(context, invite, tally, all, i, anon, expected, isSwap),
            if (isSwap && !anon && tally.slotNames.isNotEmpty && tally.slotNames.first.isNotEmpty) ...[
              const SectionHeader('Có thể nhận ca'),
              ListGroup(children: [
                for (final n in tally.slotNames.first)
                  ListRow(
                    lead: LetterAvatar(n, tone: Tone.group),
                    title: n,
                    subtitle: 'Máy của $n xét: có thể nhận',
                    trailing: ToneButton(
                      label: 'Chọn',
                      tone: Tone.group,
                      small: true,
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text:
                                'Cảm ơn $n đã nhận thay ca ${invite.title}. Mình sẽ báo quản lý theo quy định của quán.'));
                        if (context.mounted) {
                          showFlowSnack(context, 'Đã chép tin cảm ơn $n. Nhớ báo quản lý theo quy định chỗ làm.');
                        }
                      },
                    ),
                  ),
              ]),
            ],
            if (invite.options.isNotEmpty) ...[
              const SectionHeader('Kèo'),
              FlowCard(
                child: Column(children: [
                  for (var i = 0; i < invite.options.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(child: Text(invite.options[i], style: const TextStyle(fontSize: 13.5))),
                          Text('${tally.optionCounts[i]}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 4),
                        FlowBar(
                          value: tally.total == 0 ? 0 : tally.optionCounts[i] / tally.total,
                          color: context.flow.base(Tone.group),
                        ),
                      ]),
                    ),
                ]),
              ),
            ],
            NoteBox.text(
<<<<<<< Updated upstream
              'Không ai thấy lịch của ai. Bạn chỉ nhận vài bit “được/không” và kèo từ máy mỗi người.',
              icon: LucideIcons.eyeOff,
=======
              'Không ai thấy lịch của ai. Bạn chỉ nhận “được/không” và lựa chọn từ máy mỗi người.',
              icon: AppIcons.eyeOff,
>>>>>>> Stashed changes
              margin: const EdgeInsets.only(top: 4),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: () => scanAndHandle(context, ref),
                icon: const Icon(AppIcons.scanLine),
                label: const Text('Quét câu trả lời'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pasteMany(context, invite),
                icon: const Icon(AppIcons.clipboardPaste),
                label: const Text('Dán nhiều mã'),
              ),
              TextButton.icon(
                onPressed: () => _sampleReplies(team!, invite),
                icon: const Icon(AppIcons.flaskConical),
                label: const Text('Thành viên mẫu trả lời'),
              ),
            ]),
            const SizedBox(height: 12),
            if (!isSwap)
              ToneButton(
                label: tally.best < 0
                    ? 'Chưa có khung nào được'
<<<<<<< Updated upstream
                    : 'Chốt K${tally.best + 1}${bestOpt >= 0 && tally.optionCounts[bestOpt] > 0 ? ' · ${invite.options[bestOpt]}' : ''}',
                icon: LucideIcons.calendarCheck,
=======
                    : 'Chốt khung ${tally.best + 1}${bestOpt >= 0 && tally.optionCounts[bestOpt] > 0 ? ' · ${invite.options[bestOpt]}' : ''}',
                icon: AppIcons.calendarCheck,
>>>>>>> Stashed changes
                tone: Tone.group,
                expand: true,
                onPressed: tally.best < 0
                    ? null
                    : () => _lock(context, data, team!, invite, tally.best,
                        bestOpt >= 0 && tally.optionCounts[bestOpt] > 0 ? invite.options[bestOpt] : null, tally),
              ),
          ]);
        },
      ),
    );
  }

  Widget _slotCard(BuildContext context, AskInvite invite, Tally tally, List<AskReply> all, int i, bool anon,
      int expected, bool isSwap) {
    final p = context.flow;
    final best = i == tally.best;
    final s = invite.slots[i];
    return FlowCard(
      margin: const EdgeInsets.only(bottom: 8),
      tone: best ? Tone.group : null,
      borderColor: best ? p.base(Tone.group) : null,
      borderWidth: 2,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                'K${i + 1} · ${weekdayName(s.start).replaceFirst('Thứ ', 'T')} ${dm(s.start)} · ${hm(s.start)}–${hm(s.end)}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
          ),
          if (best) ToneChip(isSwap ? 'Có người nhận' : 'Đông nhất', icon: AppIcons.star, tone: Tone.group),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: anon
                ? const Muted('Chỉ hiện số người', size: 12)
                : DotRow(
                    names: [for (final r in all) r.name],
                    yes: [for (final r in all) i < r.slotYes.length && r.slotYes[i]]),
          ),
          Text.rich(TextSpan(children: [
            TextSpan(
                text: '${tally.slotCounts[i]}',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: p.strong(Tone.group))),
            TextSpan(text: '/$expected', style: TextStyle(fontSize: 13, color: p.ink2)),
          ])),
        ]),
      ]),
    );
  }

  Future<void> _pasteMany(BuildContext context, AskInvite invite) async {
    final text = TextEditingController();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text != null && clip!.text!.contains(AskProtocol.replyPrefix)) text.text = clip.text!;
    if (!context.mounted) return;
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dán nhiều mã trả lời'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Muted('Chép cả đoạn chat Zalo có nhiều mã MFR1.… rồi dán vào đây. App tự tách từng mã.', size: 12.5),
          const SizedBox(height: 8),
          TextField(controller: text, maxLines: 6, decoration: const InputDecoration(hintText: 'MFR1.… MFR1.…')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, text.text), child: const Text('Nhận')),
        ],
      ),
    );
    if (v == null || v.trim().isEmpty || !context.mounted) return;
    await handleScannedCode(context, ref, v);
  }

  /// Demo: thành viên mẫu có mã lịch thì tự trả lời từ mã đó (không cần máy thứ hai).
  /// Khung ngoài tuần của mã được dời về cùng thứ, cùng giờ trong tuần đó (giả định lịch lặp tuần).
  Future<void> _sampleReplies(Team team, AskInvite invite) async {
    final repo = await ref.read(repoProvider.future);
    var n = 0;
    for (final m in team.members) {
      final code = m.availabilityCode;
      if (code == null) continue;
      final w = AvailabilityCodec.decode(code);
      if (w == null) continue;
      bool free(TimeRange s) {
        final weeks = (dateOnly(s.start).difference(w.weekStart).inDays / 7).floor();
        final shifted = TimeRange(addDays(s.start, -7 * weeks), addDays(s.end, -7 * weeks));
        return w.isFree(shifted);
      }

      final yes = invite.slots.map(free).toList();
      final opt = List<bool>.generate(invite.options.length, (i) => (m.name.length + i) % invite.options.length == 0);
      final reply = AskReply(askId: invite.id, name: m.name, slotYes: yes, optionYes: opt);
      await repo.upsertReply(ReplyRecord(
        id: newId(),
        askId: invite.id,
        name: m.name,
        code: AskProtocol.encodeReply(reply),
        receivedAt: DateTime.now(),
      ));
      n++;
    }
    ref.invalidate(repliesProvider(invite.id));
    ref.invalidate(appDataProvider);
    if (mounted) {
      showFlowSnack(context, n == 0 ? 'Nhóm này chưa có thành viên mẫu có mã lịch.' : '$n thành viên mẫu đã trả lời.');
    }
  }

  Future<void> _lock(
      BuildContext context, AppData data, Team team, AskInvite invite, int best, String? option, Tally tally) async {
    final slot = invite.slots[best];
    final repo = await ref.read(repoProvider.future);
    await repo.insertEvent(CalEvent(
      id: newId(),
      kind: EventKind.meeting,
      title: invite.title,
      location: option,
      start: slot.start,
      end: slot.end,
      teamId: team.id,
    ));
    ref.invalidate(appDataProvider);
    final msg = 'Chốt ${invite.title}: ${weekdayName(slot.start)} ${dm(slot.start)}, ${hm(slot.start)}–${hm(slot.end)}'
        '${option == null ? '' : ' tại $option'}. ${tally.slotCounts[best]}/${tally.total} bạn được. Mọi người xác nhận giúp mình nhé!';
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
<<<<<<< Updated upstream
            Text('Đã chốt K${best + 1}', style: ctx.text.titleLarge),
            Muted(
                '${weekdayName(slot.start)} ${dm(slot.start)} · ${hm(slot.start)}–${hm(slot.end)}${option == null ? '' : ' · $option'}'),
            const SectionHeader('Tin mời để dán Zalo'),
            CodeBox(msg, mono: false),
            const SizedBox(height: 12),
            ToneButton(
              label: 'Sao chép tin mời',
              icon: LucideIcons.copy,
=======
            Row(children: [
              const LeadIcon(AppIcons.partyPopper, tone: Tone.group, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Đã chốt buổi hẹn!', style: ctx.text.titleLarge),
                  Muted('${slotDayLabel(slot.start, DateTime.now())} · ${hm(slot.start)}–${hm(slot.end)}'
                      '${option == null ? '' : ' · $option'}'),
                ]),
              ),
            ]),
            const SectionHeader('Tin mời gửi nhóm'),
            CodeBox(msg, mono: false),
            const SizedBox(height: 12),
            ToneButton(
              label: 'Gửi tin mời qua Zalo',
              icon: AppIcons.send,
>>>>>>> Stashed changes
              expand: true,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: msg));
                if (ctx.mounted) showFlowSnack(ctx, 'Đã chép. Dán vào nhóm Zalo.');
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await writeOneToPhone(ctx, ref, invite.title, slot.start, slot.end, location: option);
                if (ctx.mounted) {
                  showFlowSnack(ctx, ok ? 'Đã ghi vào lịch điện thoại' : 'Chưa ghi được. Kiểm tra quyền Lịch.');
                }
              },
              icon: const Icon(AppIcons.calendarCheck),
              label: const Text('Ghi vào lịch điện thoại'),
            ),
            const SizedBox(height: 6),
            const Muted('Buổi hẹn đã vào lịch MyFlow và sẽ tự kiểm lại khi lịch của bạn đổi (C8).', size: 12),
          ]),
        ),
      ),
    );
  }
}
