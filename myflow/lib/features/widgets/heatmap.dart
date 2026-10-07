import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/availability_codec.dart';

/// Bản đồ giờ rảnh chung (C4): ô càng đậm càng nhiều người rảnh.
class AvailabilityHeatmap extends StatelessWidget {
  const AvailabilityHeatmap({super.key, required this.heat, this.cellHeight = 9});
  final List<double> heat; // 210 giá trị 0..1
  final double cellHeight;

  static const _days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    const n = WeekAvailability.slotsPerDay;
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 32),
            for (final d in _days) Expanded(child: Center(child: Text(d, style: theme.textTheme.labelSmall))),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < n; s++)
          Row(
            children: [
              SizedBox(
                width: 32,
                height: cellHeight,
                child: s % 4 == 0
                    ? Text('${7 + s ~/ 2}h', style: theme.textTheme.labelSmall?.copyWith(fontSize: 8))
                    : null,
              ),
              for (var d = 0; d < 7; d++)
                Expanded(
                  child: Container(
                    height: cellHeight,
                    margin: const EdgeInsets.all(0.5),
                    color: FlowColors.group.withValues(alpha: 0.08 + 0.85 * heat[d * n + s]),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 6),
        Text('Ô đậm: nhiều người rảnh. Ô nhạt: ít người rảnh.', style: theme.textTheme.bodySmall),
      ],
    );
  }
}
