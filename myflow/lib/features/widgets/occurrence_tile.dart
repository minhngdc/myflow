import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import 'kind_style.dart';
import 'ui.dart';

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
            )
          : null,
      chevron: onTap != null,
      onTap: onTap,
    );
  }
}
