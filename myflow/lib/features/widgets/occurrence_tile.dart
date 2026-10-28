import 'package:flutter/material.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import 'kind_style.dart';
import 'ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Một buổi trong danh sách lịch: cột giờ, vạch màu theo loại, tên và phòng.
/// Đỏ khi trùng giờ, tím khi vừa đổi theo thông báo. Hạn nộp chỉ có một mốc giờ.
class OccurrenceTile extends StatelessWidget {
  const OccurrenceTile({
    super.key,
    required this.o,
    this.label,
    this.conflict = false,
    this.onTap,
    this.showDate = false,
    this.now,
  });
  final Occurrence o;
  final String? label;
  final bool conflict;
  final VoidCallback? onTap;

  /// Hiện ngày (khi danh sách trải nhiều ngày).
  final bool showDate;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final private = o.event.isPrivate;
    final tone = private ? Tone.neutral : kindTone(o.event.kind);
    final t = now ?? DateTime.now();
    final live = !o.event.isDeadline && !o.start.isAfter(t) && o.end.isAfter(t);
    final past = o.event.isDeadline ? o.start.isBefore(t) : !o.end.isAfter(t);
    final moved = o.changed && !o.extra && (o.location ?? '') != (o.event.location ?? '');
    final meta = <String>[
      if (showDate) dayLabel(o.start, t),
      if (private) 'Chỉ bạn thấy' else if (o.location != null && o.location!.isNotEmpty && !moved) o.location!,
      if (label != null) label!,
    ];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 46,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hm(o.start),
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: past ? p.ink3 : p.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text(o.event.isDeadline ? 'hạn' : hm(o.end),
                    style:
                        TextStyle(fontSize: 12.5, color: p.ink3, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
            Container(
              width: 4,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: conflict ? p.base(Tone.alert) : (private ? p.ink3 : p.base(tone)),
                borderRadius: BorderRadius.circular(2),
              ),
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
    );
  }
}
