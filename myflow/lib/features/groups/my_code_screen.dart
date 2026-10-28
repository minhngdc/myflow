import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/busy.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/heatmap.dart';
import '../widgets/ui.dart';
import 'ask_create_screen.dart';
import 'team_detail_screen.dart';

const _levels = ['answer', 'busy', 'blur1', 'blur2'];
const _levelLabels = ['Chỉ trả lời', 'Đầy đủ', 'Mờ 1 giờ', 'Mờ 2 giờ'];

/// Giờ rảnh & mức chia sẻ (C3, C4): chọn mức chia sẻ với từng nhóm, xem đúng thứ nhóm sẽ thấy rồi mới tạo mã.
/// Mã lịch (17K): 210 ô nửa giờ 7h–22h ≈ 27 byte + đầu mã → base64url; có hạn dùng, thu hồi được.
class MyCodeScreen extends ConsumerStatefulWidget {
  const MyCodeScreen({super.key, this.teamId});
  final String? teamId;

  @override
  ConsumerState<MyCodeScreen> createState() => _MyCodeScreenState();
}

class _MyCodeScreenState extends ConsumerState<MyCodeScreen> {
  String? _teamId;
  List<TimeRange>? _busy;
  late final DateTime _monday = startOfWeek(DateTime.now());
  (int, int)? _sel;

  @override
  void initState() {
    super.initState();
    _teamId = widget.teamId;
    _load();
  }

  Future<void> _load() async {
    final data = await ref.read(appDataProvider.future);
    final busy = await myBusy(data, _monday, addDays(_monday, 7));
    if (mounted) setState(() => _busy = busy);
  }

  int _blur(String level) => level == 'blur1' ? 1 : (level == 'blur2' ? 2 : 0);

  List<bool> _bits(List<TimeRange> busy, String level) =>
      AvailabilityCodec.busyBits(busy, _monday, blurHours: _blur(level));

  Future<void> _setLevel(Team team, String level) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('share_${team.id}', level);
    ref.invalidate(appDataProvider);
  }

  Future<void> _issue(Team team, String level, List<TimeRange> busy) async {
    final code = AvailabilityCodec.encode(_bits(busy, level), _monday, level: level == 'busy' ? 1 : _blur(level) + 1);
    final expires = addDays(_monday, 7);
    final repo = await ref.read(repoProvider.future);
    await repo.issueCode(code, teamId: team.id, level: level, expires: expires);
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    await showCodeShareSheet(
      context,
      title: 'Mã lịch tuần ${dm(_monday)}',
      subtitle: '${team.name} · ${_levelLabels[_levels.indexOf(level)]} · hết hạn ${dm(expires)}',
      code: code,
      message: 'Mã lịch MyFlow của mình tuần này (chỉ bận/rảnh, không có tên môn):\n$code',
      note: 'Khung riêng tư luôn hiện là bận. Thu hồi được bất cứ lúc nào trong mục Mã đã phát.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final codesAsync = ref.watch(issuedCodesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Giờ rảnh & mức chia sẻ')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final busy = _busy;
          if (busy == null) return const LoadingView();
          if (data.teams.isEmpty) {
            return const EmptyState(
<<<<<<< Updated upstream
                icon: LucideIcons.users, title: 'Chưa có nhóm', message: 'Tạo nhóm ở tab Nhóm trước.');
=======
                icon: AppIcons.usersRound, title: 'Chưa có nhóm', message: 'Tạo nhóm ở tab Nhóm trước.');
>>>>>>> Stashed changes
          }
          final team = data.team(_teamId ?? '') ?? data.teams.first;
          final level = team.kind == 'class' ? 'answer' : (data.settings['share_${team.id}'] ?? 'blur2');
          final lv = _levels.indexOf(level).clamp(0, 3);
          final mine = _bits(busy, level);
          final preview = List<double>.generate(mine.length, (i) => mine[i] ? 0 : 1);
          final (heat, people) = teamHeat(data, team, _monday);
          final codes = (codesAsync.value ?? const <IssuedCode>[]).where((c) => c.teamId == team.id).toList();
          final last = codes.isEmpty ? null : codes.first;
          const n = WeekAvailability.slotsPerDay;
          final sel = _sel;
          return FlowList(bottom: 32, children: [
            DropdownButtonFormField<String>(
              initialValue: team.id,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Nhóm'),
              items: [for (final t in data.teams) DropdownMenuItem(value: t.id, child: Text(t.name))],
              onChanged: (v) => setState(() {
                _teamId = v;
                _sel = null;
              }),
            ),
            SectionHeader('Mức chia sẻ với ${team.name}'),
            FlowSegmented<int>(
              values: const [0, 1, 2, 3],
              labels: _levelLabels,
              selected: lv,
              onChanged: (v) {
                if (team.kind == 'class' && v != 0) {
                  showFlowSnack(context, 'Nhóm cả lớp chỉ dùng mức Chỉ trả lời.');
                  return;
                }
                _setLevel(team, _levels[v]);
              },
            ),
            const SectionHeader('Xem như nhóm thấy'),
            if (lv == 0)
              FlowCard(
                child: Text.rich(TextSpan(style: const TextStyle(fontSize: 13.5), children: [
                  const TextSpan(text: 'Nhóm chỉ nhận câu trả lời của bạn cho từng lời hỏi, ví dụ '),
                  const TextSpan(text: '“K2: Được”', style: TextStyle(fontWeight: FontWeight.w700)),
                  const TextSpan(text: '. Không có bản đồ, không có mã tuần.'),
                ])),
              )
            else ...[
              FlowCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Muted(lv == 1 ? 'Từng nửa giờ' : 'Khối ${_blur(level)} giờ: không biết bạn bận lúc nào trong khối',
                      size: 12),
                  const SizedBox(height: 6),
                  AvailabilityHeatmap(heat: preview, cellHeight: 6, busyMode: true),
                ]),
              ),
              if (last != null) ...[
                CodeBox(last.code, strike: !last.active),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Muted('${last.code.length} ký tự · hết hạn ${dm(last.expires)}', size: 12)),
                  if (last.revoked)
                    const ToneChip('Đã thu hồi', tone: Tone.alert)
                  else if (!last.active)
                    const ToneChip('Hết hạn')
                  else
                    TextButton(
                      onPressed: () async {
                        final repo = await ref.read(repoProvider.future);
                        await repo.revokeCode(last.code);
                        ref.invalidate(appDataProvider);
                        if (context.mounted) {
                          showFlowSnack(context, 'Đã thu hồi mã. Nhóm sẽ thấy “hết hiệu lực” khi quét lại.');
                        }
                      },
                      child: const Text('Thu hồi mã'),
                    ),
                ]),
              ],
              const SizedBox(height: 8),
              ToneButton(
<<<<<<< Updated upstream
                label: last == null || !last.active ? 'Tạo mã tuần này' : 'Tạo mã mới',
                icon: LucideIcons.qrCode,
=======
                label: last == null || !last.active ? 'Tạo mã giờ rảnh tuần này' : 'Tạo mã mới',
                icon: AppIcons.qrCode,
>>>>>>> Stashed changes
                expand: true,
                onPressed: () => _issue(team, level, busy),
              ),
            ],
            SectionHeader('Bản đồ giờ rảnh chung · $people người'),
            if (lv == 0 && team.kind == 'class')
<<<<<<< Updated upstream
              NoteBox.text('Nhóm đang ở mức chỉ trả lời nên bản đồ bị ẩn. Dùng Hỏi giờ để chốt.',
                  icon: LucideIcons.eyeOff)
=======
              NoteBox.text('Cả lớp chỉ trả lời được/không nên không có bản đồ. Dùng lời hẹn để chốt giờ.',
                  icon: AppIcons.eyeOff)
>>>>>>> Stashed changes
            else ...[
              FlowCard(
                child: AvailabilityHeatmap(
                    heat: heat, people: people, selected: sel, onTap: (d, s) => setState(() => _sel = (d, s))),
              ),
              if (sel != null)
                FlowCard(
                  tone: Tone.group,
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                            '${weekdayName(WeekAvailability.slotStart(_monday, sel.$1, sel.$2))} '
                            '${dm(WeekAvailability.slotStart(_monday, sel.$1, sel.$2))} · ${hm(WeekAvailability.slotStart(_monday, sel.$1, sel.$2))}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Muted('${(heat[sel.$1 * n + sel.$2] * people).round()}/$people người rảnh', size: 12),
                      ]),
                    ),
                    ToneButton(
                      label: 'Hỏi giờ',
                      tone: Tone.group,
                      small: true,
                      onPressed: () {
                        final s = WeekAvailability.slotStart(_monday, sel.$1, sel.$2);
                        pushScreen(
                            context,
                            AskCreateScreen(
                                teamId: team.id, prefill: TimeRange(s, s.add(const Duration(minutes: 90)))));
                      },
                    ),
                  ]),
                )
              else
                Muted('Chạm vào một ô để Hỏi giờ đúng vùng đó.', size: 12),
            ],
            if (codes.length > 1) ...[
              const SectionHeader('Mã đã phát cho nhóm này'),
              ListGroup(children: [
                for (final c in codes)
                  ListRow(
<<<<<<< Updated upstream
                    lead: LeadIcon(LucideIcons.qrCode, tone: c.active ? Tone.group : Tone.neutral),
                    title: '${shareLevelLabels[c.level] ?? c.level} · tuần ${dm(c.createdAt)}',
                    subtitle: 'Hết hạn ${dm(c.expires)}',
=======
                    lead: LeadIcon(AppIcons.qrCode, tone: c.active ? Tone.group : Tone.neutral),
                    title: shareLevelLabels[c.level] ?? c.level,
                    subtitle: 'Gửi ${dm(c.createdAt)} · hết hạn ${dm(c.expires)}',
>>>>>>> Stashed changes
                    trailing: c.revoked
                        ? const ToneChip('Đã thu hồi', tone: Tone.alert)
                        : (c.active ? null : const ToneChip('Hết hạn')),
                  ),
              ]),
            ],
            const SizedBox(height: 12),
            NoteBox.text(
              'Mỗi lần chia sẻ là một lần đồng ý rõ, có hạn dùng và thu hồi được. Mã chỉ có ô bận/rảnh, '
              'không có tên môn, phòng hay nội dung.',
              icon: AppIcons.shieldCheck,
            ),
          ]);
        },
      ),
    );
  }
}
