import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/availability_codec.dart';
import '../../domain/meet_suggester.dart';
import '../../domain/models.dart';
import 'ui.dart';

IconData purposeIcon(MeetPurpose p) => switch (p) {
      MeetPurpose.study => LucideIcons.bookOpen,
      MeetPurpose.work => LucideIcons.briefcase,
      MeetPurpose.coffee => LucideIcons.coffee,
      MeetPurpose.meal => LucideIcons.utensils,
      MeetPurpose.hangout => LucideIcons.partyPopper,
    };

/// Mã giờ rảnh còn hạn của các thành viên trong nhóm.
List<WeekAvailability> teamCodes(Team team, DateTime now) => [
      for (final m in team.members)
        if (m.availabilityCode != null)
          if (AvailabilityCodec.decode(m.availabilityCode!) case final w? when w.expires.isAfter(now)) w,
    ];

/// Gợi ý giờ hẹn cho một nhóm từ lịch của mình (đủ 24 giờ) và mã giờ rảnh của thành viên.
List<SlotSuggestion> suggestForTeam(
  AppData data,
  Team? team,
  MeetPreset preset, {
  int? minutes,
  bool lateNight = false,
  int count = 3,
  DateTime? now,
  List<TimeRange>? myBusy,
}) {
  final t = now ?? DateTime.now();
  final busy = myBusy ?? data.occurrences(dateOnly(t), addDays(dateOnly(t), 8)).map((o) => o.range).toList();
  return MeetSuggester.suggest(
    preset: preset,
    now: t,
    myBusy: busy,
    others: team == null ? const [] : teamCodes(team, t),
    minutes: minutes,
    myWindowStart: data.meetFrom,
    myWindowEnd: data.meetTo,
    lateNight: lateNight,
    count: count,
  );
}

/// Hàng chip chọn mục đích buổi hẹn.
class PurposeChips extends StatelessWidget {
  const PurposeChips({super.key, required this.selected, required this.onChanged});
  final MeetPurpose selected;
  final ValueChanged<MeetPurpose> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return SizedBox(
      height: 40,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final preset in MeetPreset.all)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              selected: preset.purpose == selected,
              onSelected: (_) => onChanged(preset.purpose),
              showCheckmark: false,
              avatar: Icon(purposeIcon(preset.purpose),
                  size: 16, color: preset.purpose == selected ? p.strong(Tone.group) : p.ink2),
              label: Text(preset.label),
              selectedColor: p.soft(Tone.group),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: preset.purpose == selected ? p.strong(Tone.group) : p.ink2,
              ),
            ),
          ),
      ]),
    );
  }
}

/// Một khung giờ được gợi ý: "Tối mai · 19:30–21:00", số người rảnh, nhãn "Giờ đẹp".
class SuggestionTile extends StatelessWidget {
  const SuggestionTile({super.key, required this.s, required this.onTap, this.added = false, this.now});
  final SlotSuggestion s;
  final VoidCallback onTap;
  final bool added;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final t = now ?? DateTime.now();
    final late = !sameDay(s.range.end, s.range.start) || s.range.end.hour >= 23;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: p.soft(Tone.group), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(shortWeekday(s.range.start),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.strong(Tone.group))),
              Text('${s.range.start.day}',
                  style:
                      TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.strong(Tone.group), height: 1.1)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${slotDayLabel(s.range.start, t)} · ${hm(s.range.start)}–${hm(s.range.end)}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ToneChip(
                  s.total == 1
                      ? 'Bạn rảnh'
                      : (s.everyone ? 'Cả ${s.total} người rảnh' : '${s.free}/${s.total} người rảnh'),
                  icon: LucideIcons.users,
                  tone: s.everyone ? Tone.group : Tone.neutral,
                ),
                if (s.sweet) const ToneChip('Giờ đẹp', icon: LucideIcons.sparkles, tone: Tone.deadline),
                if (late) const ToneChip('Khuya', icon: LucideIcons.moon),
              ]),
            ]),
          ),
          Icon(added ? LucideIcons.circleCheck : LucideIcons.circlePlus,
              color: added ? p.base(Tone.group) : p.strong(Tone.klass)),
        ]),
      ),
    );
  }
}
