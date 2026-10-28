import 'package:flutter/material.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import 'kind_style.dart';
import 'ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Một buổi trong danh sách: ô biểu tượng theo loại, chữ đỏ khi trùng, tím khi vừa đổi.
class OccurrenceTile extends StatelessWidget {
  const OccurrenceTile(
      {super.key,
      required this.o,
      this.label,
      this.conflict = false,
      this.onTap});
  final Occurrence o;
  final String? label;
  final bool conflict;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final private = o.event.isPrivate;
    final sub = <String>[
      '${hm(o.start)}–${hm(o.end)}',
      if (private) 'Chỉ bạn thấy' else if (o.location != null && o.location!.isNotEmpty) o.location!,
      if (label != null) label!,
    ].join(' · ');
    final moved = o.changed && !o.extra && (o.location ?? '') != (o.event.location ?? '');
    return ListRow(
      lead: LeadIcon(private ? LucideIcons.lock : kindIcon(o.event.kind),
          tone: conflict ? Tone.alert : (private ? Tone.neutral : kindTone(o.event.kind))),
      title: private ? 'Riêng tư' : o.event.title,
      subtitle: sub,
      subtitleWidget: conflict || o.changed
          ? Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                conflict
                    ? 'Trùng giờ hoặc không kịp di chuyển'
                    : (o.extra ? 'Học bù' : (moved ? 'Đã đổi phòng từ ${o.event.location}' : 'Đã đổi giờ')),
                style: TextStyle(fontSize: 12.5, color: conflict ? p.strong(Tone.alert) : p.strong(Tone.suggest)),
              ),
<<<<<<< Updated upstream
            )
          : null,
      chevron: onTap != null,
      onTap: onTap,
=======
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(private ? 'Riêng tư' : o.event.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700, color: past ? p.ink3 : p.ink, height: 1.25)),
                      ),
                      if (live) ...[
                        const SizedBox(width: 6),
                        const ToneChip('Đang diễn ra', tone: Tone.group),
                      ],
                    ]),
                    const SizedBox(height: 3),
                    Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(private ? AppIcons.lock : kindIcon(o.event.kind), size: 14, color: p.ink3),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(meta.isEmpty ? eventKindLabel(o.event.kind) : meta.join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.quicksand(fontSize: 13, color: p.ink2)),
                        ),
                      ]),
                      if (moved) ChangePair(before: o.event.location, after: o.location ?? ''),
                      if (conflict) const ToneChip('Trùng giờ', icon: AppIcons.triangleAlert, tone: Tone.alert),
                      if (o.extra) const ToneChip('Học bù', tone: Tone.suggest),
                      if (o.event.lunar) const ToneChip('Âm lịch', icon: AppIcons.moon),
                      if (o.event.isDeadline && !past)
                        ToneChip(untilText(o.start.difference(t).inMinutes), tone: Tone.deadline),
                      if (o.changed && !o.extra && !moved) const ToneChip('Đổi giờ', tone: Tone.suggest),
                    ]),
                  ]),
            ),
            if (onTap != null) Center(child: Icon(AppIcons.chevronRight, size: 18, color: p.ink3)),
          ]),
        ),
      ),
>>>>>>> Stashed changes
    );
  }
}
