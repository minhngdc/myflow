import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import 'kind_style.dart';

/// Một buổi trên lịch: thanh màu theo loại, đánh dấu khi bị đổi hoặc xung đột.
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
    final color = kindColor(o.event.kind);
    final theme = Theme.of(context);
    final sub = <String>[
      '${hm(o.start)}–${hm(o.end)}',
      if (o.location != null && o.location!.isNotEmpty) o.location!,
      if (o.extra) 'Học bù' else if (o.changed) 'Đã đổi',
    ].join(' · ');
    return Card(
      color: (conflict ? FlowColors.alert : color)
          .withValues(alpha: theme.brightness == Brightness.dark ? 0.14 : 0.07),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: conflict ? FlowColors.alert : color),
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (label != null)
                        Text(label!,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: color)),
                      Text(o.event.title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(sub, style: theme.textTheme.bodySmall),
                      if (conflict)
                        Text('Trùng hoặc không kịp di chuyển',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: FlowColors.alert)),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(kindIcon(o.event.kind), color: color, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
