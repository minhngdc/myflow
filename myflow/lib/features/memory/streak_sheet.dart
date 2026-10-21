import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/streaks.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import 'memory_actions.dart';

/// Chi tiết hai streak (N2): luật tính rõ ràng, kỷ lục, lần nghỉ miễn đứt, tự đánh dấu kỳ nghỉ.
Future<void> showStreakSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _StreakSheet(),
    );

class _StreakSheet extends ConsumerWidget {
  const _StreakSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appDataProvider).value;
    if (data == null) return const SizedBox(height: 200, child: LoadingView());
    final p = context.flow;
    final now = DateTime.now();
    final inbox = data.inboxStreak(now);
    final daysThisWeek = Streak.cleanDaysThisWeek(data.cleanDays, now);
    final weekKey = Streak.dayKey(startOfWeek(now));
    final weekPaused = (data.settings['inbox_pause'] ?? '').split(',').contains(weekKey);
    final monthKey = Streak.monthKey(now);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text('Hai streak của bạn', style: context.text.titleLarge),
          const SizedBox(height: 4),
          const Muted('App tự tính, bạn không cần tạo thêm. Kỷ lục luôn được giữ.'),
          const SizedBox(height: 14),
          if (inbox.brokeLast) ...[
            GhimSays(
              mood: GhimMood.cheer,
              text: 'Chuỗi nghỉ một nhịp, kỷ lục ${inbox.best} tuần vẫn còn đó.',
              sub: 'Tuần này đạt 5 ngày là bắt đầu lại.',
            ),
            const SizedBox(height: 14),
          ],
          FlowCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const LeadIcon(LucideIcons.inbox, tone: Tone.group),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Hộp duyệt sạch', style: context.text.titleMedium),
                    Muted('${inbox.current} tuần liên tiếp · kỷ lục ${inbox.best}', size: 13),
                  ]),
                ),
                if (inbox.freezes > 0) const ToneChip('1 lần nghỉ', icon: LucideIcons.snowflake, tone: Tone.klass),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (var i = 0; i < 7; i++) ...[
                  Expanded(child: _DayDot(day: addDays(startOfWeek(now), i), clean: data.cleanDays, now: now)),
                  if (i < 6) const SizedBox(width: 6),
                ],
              ]),
              const SizedBox(height: 10),
              Muted(
                weekPaused
                    ? 'Tuần này là kỳ nghỉ: không tính, không làm đứt chuỗi.'
                    : (daysThisWeek >= 5
                        ? 'Tuần này đã đạt ($daysThisWeek/7 ngày).'
                        : 'Tuần này $daysThisWeek/5 ngày. Mỗi ngày mở app và không để mục chờ quá 24 giờ.'),
                size: 13,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => togglePauseInboxWeek(ref),
                  icon: Icon(weekPaused ? LucideIcons.undo2 : LucideIcons.palmtree, size: 18),
                  label: Text(weekPaused ? 'Bỏ đánh dấu kỳ nghỉ' : 'Tuần này là kỳ nghỉ (đi xa, ốm)'),
                ),
              ),
            ]),
          ),
          const SectionHeader('Hội gặp đều'),
          if (data.teams.isEmpty)
            const Muted('Chưa có nhóm nào.')
          else
            ListGroup(inset: 66, children: [
              for (final t in data.teams) _TeamRow(data: data, teamId: t.id, monthKey: monthKey),
            ]),
          const SizedBox(height: 16),
          NoteBox(
            icon: LucideIcons.info,
            child: Text(
              'Hộp duyệt sạch tính theo tuần: tuần đạt khi có từ 5 trong 7 ngày bạn mở app và không còn mục chờ duyệt '
              'quá 24 giờ. Nhận hay bỏ mục đều tính như nhau, không cần duyệt vội.\n'
              'Hội gặp đều tính theo tháng: tháng đạt khi nhóm có ít nhất 1 buổi hẹn đã chốt và đã qua. '
              'Mỗi nhóm một chuỗi, chỉ hiện trên máy bạn.\n'
              'Cứ 4 kỳ đạt được thêm 1 lần nghỉ miễn đứt (giữ tối đa 1). Các con số này đang đặt tạm để thử với người dùng.',
              style: TextStyle(color: p.ink2),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.day, required this.clean, required this.now});
  final DateTime day;
  final Set<String> clean;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final ok = clean.contains(Streak.dayKey(day));
    final future = dateOnly(day).isAfter(dateOnly(now));
    final today = sameDay(day, now);
    return Column(children: [
      Container(
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ok ? p.base(Tone.group) : (future ? Colors.transparent : p.surface2),
          shape: BoxShape.circle,
          border: today && !ok ? Border.all(color: p.base(Tone.group), width: 2) : (future ? Border.all(color: p.line) : null),
        ),
        child: ok ? Icon(LucideIcons.check, size: 15, color: p.onBase(Tone.group)) : null,
      ),
      const SizedBox(height: 4),
      Text(shortWeekday(day), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.ink3)),
    ]);
  }
}

class _TeamRow extends ConsumerWidget {
  const _TeamRow({required this.data, required this.teamId, required this.monthKey});
  final AppData data;
  final String teamId;
  final String monthKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = data.team(teamId)!;
    final s = data.meetStreak(t, DateTime.now());
    final paused = (data.settings['meet_pause_${t.id}'] ?? '').split(',').contains(monthKey);
    return ListRow(
      lead: const LeadIcon(LucideIcons.usersRound, tone: Tone.group),
      title: t.name,
      subtitle: paused
          ? 'Tháng này là kỳ nghỉ'
          : '${s.current} tháng liên tiếp · kỷ lục ${s.best}${s.currentDone ? ' · tháng này đã gặp' : ''}',
      trailing: PopupMenuButton<String>(
        tooltip: 'Tuỳ chọn',
        icon: const Icon(LucideIcons.ellipsisVertical, size: 18),
        onSelected: (_) => togglePauseMeetMonth(ref, t.id),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'pause', child: Text(paused ? 'Bỏ đánh dấu kỳ nghỉ' : 'Tháng này là kỳ nghỉ')),
        ],
      ),
    );
  }
}
