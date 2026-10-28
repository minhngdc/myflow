import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/availability_codec.dart';

/// Bản đồ giờ rảnh chung (C4): ô càng đậm càng nhiều người rảnh. Chạm vào ô để Hỏi giờ đúng vùng đó.
class AvailabilityHeatmap extends StatelessWidget {
  const AvailabilityHeatmap({
    super.key,
    required this.heat,
    this.cellHeight = 8,
    this.onTap,
    this.selected,
    this.people,
    this.busyMode = false,
  });
  final List<double> heat; // mỗi ô nửa giờ 6h–24h, giá trị 0..1
  final double cellHeight;
  final void Function(int day, int slot)? onTap;
  final (int, int)? selected;

  /// Tổng số người để đọc ra "3/5 rảnh" cho trình đọc màn hình.
  final int? people;

  /// Xem trước mã lịch của chính mình: ô xám là bận.
  final bool busyMode;

  static const _days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  static const _h0 = WeekAvailability.startMin ~/ 60;

  @override
  Widget build(BuildContext context) {
    const n = WeekAvailability.slotsPerDay;
    final p = context.flow;
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 30),
            for (final d in _days)
              Expanded(
                child: Center(
                  child: Text(d, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: p.ink2)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < n; s++)
          Row(
            children: [
              SizedBox(
                width: 30,
                height: cellHeight + 2,
                child: s % 4 == 0
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Text('${_h0 + s ~/ 2}h', style: TextStyle(fontSize: 9, height: 1, color: p.ink3)),
                        ),
                      )
                    : null,
              ),
              for (var d = 0; d < 7; d++)
                Expanded(
                  child: Semantics(
                    button: onTap != null,
                    label: '${_days[d]} ${_h0 + s ~/ 2}:${s.isOdd ? '30' : '00'}: '
                        '${people == null ? '${(heat[d * n + s] * 100).round()}%' : '${(heat[d * n + s] * people!).round()}/$people'} rảnh',
                    child: GestureDetector(
                      onTap: onTap == null ? null : () => onTap!(d, s),
                      child: Container(
                        height: cellHeight,
                        margin: const EdgeInsets.all(1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          color: busyMode
                              ? (heat[d * n + s] < 0.5 ? p.ink3 : p.soft(Tone.group))
                              : Color.lerp(p.surface2, p.base(Tone.group), heat[d * n + s]),
                          border: selected != null && selected!.$1 == d && selected!.$2 == s
                              ? Border.all(color: p.ink, width: 2)
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
          Text(busyMode ? 'Xám: bận' : 'Nhạt: ít người rảnh', style: TextStyle(fontSize: 11.5, color: p.ink2)),
          Text(busyMode ? 'Xanh nhạt: rảnh' : 'Đậm: cả nhóm rảnh', style: TextStyle(fontSize: 11.5, color: p.ink2)),
        ]),
      ],
    );
  }
}
