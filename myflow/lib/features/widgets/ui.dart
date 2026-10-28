import 'dart:async';

import 'package:flutter/material.dart';
<<<<<<< Updated upstream
import 'package:lucide_icons_flutter/lucide_icons.dart';
=======
import 'package:flutter/services.dart';
import '../../core/app_icons.dart';
>>>>>>> Stashed changes

import '../../core/theme.dart';
<<<<<<< Updated upstream
=======
import 'mascot.dart';
import 'package:google_fonts/google_fonts.dart';
>>>>>>> Stashed changes

/// Thành phần giao diện dùng chung, bám theo docs/prototype (card, chip, lead, list, seg…).

/// Thẻ: nền trắng có viền, hoặc nền nhạt theo [tone] (không viền).
class FlowCard extends StatelessWidget {
  const FlowCard({
    super.key,
    required this.child,
    this.tone,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.borderColor,
    this.borderWidth = 1,
    this.radius = 20,
  });

  final Widget child;
  final Tone? tone;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final Color? borderColor;
  final double borderWidth;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final t = tone;
    final bg = t == null ? p.surface : p.soft(t);
    final border = borderColor != null
        ? Border.all(color: borderColor!, width: borderWidth)
        : (t == null ? Border.all(color: p.line) : null);
    return Padding(
      padding: margin,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: border == null ? BorderSide.none : border.top,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Dòng nhỏ đầu thẻ: biểu tượng + chữ đậm theo màu ngữ nghĩa.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.icon, this.tone = Tone.neutral, this.trailing});
  final String text;
  final IconData? icon;
  final Tone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.flow.strong(tone);
    return Row(
      children: [
        if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: 6)],
        Expanded(
          child: Text(text,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

<<<<<<< Updated upstream
/// Tiêu đề mục: chữ hoa nhỏ, màu nhạt; có thể kèm liên kết bên phải.
=======
/// Tiêu đề lớn đầu trang (kiểu TickTick): chữ đậm, dòng phụ nhạt.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.headlineSmall),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle!, style: GoogleFonts.quicksand(fontSize: 14, color: p.ink2)),
              ),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// Tiêu đề mục: chữ đậm vừa, có thể kèm số đếm và liên kết bên phải.
>>>>>>> Stashed changes
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.action, this.onAction, this.first = false});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Padding(
      padding: EdgeInsets.fromLTRB(2, first ? 6 : 20, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text.toUpperCase(),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.7, color: p.ink3)),
          ),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(action!,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.strong(Tone.klass))),
              ),
            ),
        ],
      ),
    );
  }
}

<<<<<<< Updated upstream
=======
/// Mục thu gọn được (như "Quá hạn", "Hôm nay" của TickTick).
class CollapsibleSection extends StatefulWidget {
  const CollapsibleSection({
    super.key,
    required this.title,
    required this.children,
    this.count,
    this.initiallyOpen = true,
    this.titleColor,
    this.first = false,
  });
  final String title;
  final List<Widget> children;
  final int? count;
  final bool initiallyOpen;
  final Color? titleColor;
  final bool first;

  @override
  State<CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<CollapsibleSection> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: EdgeInsets.fromLTRB(2, widget.first ? 2 : 14, 2, 8),
          child: Row(children: [
            AnimatedRotation(
              turns: _open ? 0 : -0.25,
              duration: const Duration(milliseconds: 160),
              child: Icon(AppIcons.chevronDown, size: 18, color: p.ink3),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: widget.titleColor ?? p.ink)),
            ),
            if (widget.count != null) ...[
              const SizedBox(width: 6),
              Text('${widget.count}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink3)),
            ],
          ]),
        ),
      ),
      AnimatedCrossFade(
        firstChild: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
        secondChild: const SizedBox(width: double.infinity),
        crossFadeState: _open ? CrossFadeState.showFirst : CrossFadeState.showSecond,
        duration: const Duration(milliseconds: 180),
        sizeCurve: Curves.easeOutCubic,
      ),
    ]);
  }
}

>>>>>>> Stashed changes
/// Chip trạng thái (không bấm được): nền nhạt theo sắc thái, luôn kèm chữ.
class ToneChip extends StatelessWidget {
  const ToneChip(this.text, {super.key, this.icon, this.tone = Tone.neutral, this.outline = false});
  final String text;
  final IconData? icon;
  final Tone tone;
  final bool outline;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = tone == Tone.neutral ? p.ink2 : p.strong(tone);
    final bg = outline ? Colors.transparent : (tone == Tone.neutral ? p.surface2 : p.soft(tone));
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        border: outline ? Border.all(color: p.line) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 5)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg)),
          ),
        ],
      ),
    );
  }
}

/// Chip bấm được (bộ lọc, lựa chọn), vùng chạm ≥ 40dp.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, this.selected = false, this.onTap, this.icon, this.child});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = selected ? p.strong(Tone.klass) : p.ink2;
    return Material(
      color: selected ? p.soft(Tone.klass) : p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? Colors.transparent : p.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: child ??
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
                    Flexible(
                      child: Text(label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

/// Ô biểu tượng vuông bo góc đầu dòng.
class LeadIcon extends StatelessWidget {
  const LeadIcon(this.icon, {super.key, this.tone = Tone.neutral, this.size = 40, this.child, this.background});
  final IconData? icon;
  final Tone tone;
  final double size;
  final Widget? child;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final fg = tone == Tone.neutral ? p.ink2 : p.strong(tone);
    final bg = background ?? (tone == Tone.neutral ? p.surface2 : p.soft(tone));
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.3)),
      child: child ?? Icon(icon, color: fg, size: size * 0.55),
    );
  }
}

/// Avatar chữ cái đầu.
class LetterAvatar extends StatelessWidget {
  const LetterAvatar(this.name, {super.key, this.tone = Tone.klass, this.size = 32});
  final String name;
  final Tone tone;
  final double size;

  static const _cycle = [Tone.klass, Tone.group, Tone.deadline, Tone.suggest, Tone.shift];
  static Tone toneFor(int i) => _cycle[i % _cycle.length];

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.soft(tone), shape: BoxShape.circle),
      child: Text(letter, style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w700, color: p.strong(tone))),
    );
  }
}

/// Danh sách bo góc có đường kẻ giữa các dòng.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children, this.margin = EdgeInsets.zero});
  final List<Widget> children;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(Divider(height: 1, thickness: 1, color: p.line));
      items.add(children[i]);
    }
    return Padding(
      padding: margin,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: p.line)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: items),
      ),
    );
  }
}

/// Một dòng trong [ListGroup].
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    this.lead,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.onTap,
    this.strike = false,
    this.chevron = false,
  });
  final Widget? lead;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool strike;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (lead != null) ...[lead!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: strike ? p.ink3 : p.ink,
                          decoration: strike ? TextDecoration.lineThrough : null,
                        )),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
<<<<<<< Updated upstream
                        child: Text(subtitle!, style: TextStyle(fontSize: 12.5, color: p.ink2, height: 1.4)),
=======
                        child: Text(subtitle!, style: GoogleFonts.quicksand(fontSize: 13, color: p.ink2, height: 1.35)),
>>>>>>> Stashed changes
                      ),
                    if (subtitleWidget != null) subtitleWidget!,
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
<<<<<<< Updated upstream
              if (chevron) ...[const SizedBox(width: 4), Icon(LucideIcons.chevronRight, color: p.ink3)],
=======
              if (chevron) ...[const SizedBox(width: 2), Icon(AppIcons.chevronRight, size: 18, color: p.ink3)],
>>>>>>> Stashed changes
            ],
          ),
        ),
      ),
    );
  }
}

<<<<<<< Updated upstream
=======
/// Ô tick tròn kiểu TickTick: viền màu theo mức ưu tiên (đỏ cao, vàng vừa, xanh thấp).
class TaskCheck extends StatelessWidget {
  const TaskCheck({super.key, required this.done, required this.priority, required this.onTap, this.size = 22});
  final bool done;
  final int priority;
  final VoidCallback onTap;
  final double size;

  static Color colorFor(BuildContext context, int priority) {
    final p = context.flow;
    return switch (priority) {
      3 => p.base(Tone.alert),
      2 => p.base(Tone.deadline),
      1 => p.base(Tone.klass),
      _ => p.ink3
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = done ? context.flow.ink3 : colorFor(context, priority);
    return Semantics(
      checked: done,
      button: true,
      label: done ? 'Bỏ đánh dấu xong' : 'Đánh dấu xong',
      child: InkResponse(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        radius: 22,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? c : c.withValues(alpha: 0.08),
                border: Border.all(color: c, width: 1.8),
              ),
              child: done ? Icon(AppIcons.check, size: size * 0.62, color: Colors.white) : null,
            ),
          ),
        ),
      ),
    );
  }
}

>>>>>>> Stashed changes
/// Trạng thái trống có biểu tượng lớn và nút hành động.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actions = const [],
    this.tone = Tone.group,
  });
  final IconData icon;
  final String title;
  final String? message;
  final List<Widget> actions;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: p.soft(tone), borderRadius: BorderRadius.circular(24)),
            child: Icon(icon, size: 40, color: p.strong(tone)),
          ),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: context.text.titleLarge),
          if (message != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
<<<<<<< Updated upstream
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(message!, textAlign: TextAlign.center, style: TextStyle(color: p.ink2, fontSize: 13.5)),
=======
              constraints: const BoxConstraints(maxWidth: 310),
              child: Text(message!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.quicksand(color: p.ink2, fontSize: 14.5, height: 1.45)),
>>>>>>> Stashed changes
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Ghi chú nền xám (hoặc theo sắc thái).
class NoteBox extends StatelessWidget {
  const NoteBox({super.key, required this.icon, required this.child, this.tone, this.margin = EdgeInsets.zero});
  NoteBox.text(String text, {super.key, required this.icon, this.tone, this.margin = EdgeInsets.zero})
      : child = Text(text);
  final IconData icon;
  final Widget child;
  final Tone? tone;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final t = tone;
    final fg = t == null ? p.ink2 : p.strong(t);
    return Padding(
      padding: margin,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: t == null ? p.surface2 : p.soft(t), borderRadius: BorderRadius.circular(14)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 18, color: fg)),
            const SizedBox(width: 10),
            Expanded(
<<<<<<< Updated upstream
              child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12.5, color: fg, height: 1.45), child: child),
=======
              child: DefaultTextStyle.merge(
                  style: GoogleFonts.quicksand(fontSize: 13.5, color: fg, height: 1.45), child: child),
>>>>>>> Stashed changes
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh tiến độ bo tròn.
class FlowBar extends StatelessWidget {
  const FlowBar({super.key, required this.value, this.color, this.height = 8});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: p.surface3)),
          FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0).toDouble(),
            child: ColoredBox(color: color ?? p.base(Tone.klass), child: const SizedBox.expand()),
          ),
        ]),
      ),
    );
  }
}

/// Phòng cũ gạch ngang → phòng mới tô màu.
class ChangePair extends StatelessWidget {
  const ChangePair({super.key, this.before, required this.after, this.note});
  final String? before;
  final String after;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (before != null && before!.isNotEmpty) ...[
          Text(before!,
              style: TextStyle(
<<<<<<< Updated upstream
                  decoration: TextDecoration.lineThrough, color: p.ink3, fontWeight: FontWeight.w600, fontSize: 13)),
          Icon(LucideIcons.arrowRight, size: 16, color: p.ink2),
=======
                  decoration: TextDecoration.lineThrough,
                  decorationColor: oldColor,
                  color: oldColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5)),
          Icon(AppIcons.arrowRight, size: 15, color: light ? Colors.white : p.ink2),
>>>>>>> Stashed changes
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(color: p.base(Tone.klass), borderRadius: BorderRadius.circular(6)),
          child: Text(after, style: TextStyle(color: p.onAccent, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
        if (note != null) Text(note!, style: TextStyle(fontSize: 12, color: p.ink3)),
      ],
    );
  }
}

/// Đếm ngược ngày/giờ/phút, tự cập nhật mỗi phút.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.target});
  final DateTime target;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    var d = widget.target.difference(DateTime.now());
    if (d.isNegative) d = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    Widget box(String v, String l) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(v,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: p.strong(Tone.deadline),
                      fontFeatures: const [FontFeature.tabularFigures()])),
              Text(l, style: TextStyle(fontSize: 11, color: p.ink2)),
            ]),
          ),
        );
    return Row(children: [
      box(two(d.inDays), 'ngày'),
      const SizedBox(width: 8),
      box(two(d.inHours % 24), 'giờ'),
      const SizedBox(width: 8),
      box(two(d.inMinutes % 60), 'phút'),
    ]);
  }
}

/// Bộ chọn dạng viên thuốc (giống .seg của prototype).
class FlowSegmented<T> extends StatelessWidget {
  const FlowSegmented(
      {super.key, required this.values, required this.labels, required this.selected, required this.onChanged});
  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(999)),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(values[i]),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minHeight: 38),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  decoration: BoxDecoration(
                    color: values[i] == selected ? p.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: values[i] == selected
                        ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 1))]
                        : null,
                  ),
                  child: Text(labels[i],
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: values[i] == selected ? p.ink : p.ink2)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bảng nhãn – giá trị hai cột.
class KvList extends StatelessWidget {
  const KvList(this.rows, {super.key});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: [
        for (final (k, v) in rows)
          TableRow(children: [
            Padding(
<<<<<<< Updated upstream
              padding: const EdgeInsets.only(right: 14, bottom: 6),
              child: Text(k, style: TextStyle(fontSize: 13.5, color: p.ink2)),
=======
              padding: const EdgeInsets.only(right: 14, bottom: 7),
              child: Text(k, style: GoogleFonts.quicksand(fontSize: 14, color: p.ink2)),
>>>>>>> Stashed changes
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(v, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: p.ink)),
            ),
          ]),
      ],
    );
  }
}

/// Hộp chữ mã (MFA1., MFW1.…), chọn được để chép tay.
class CodeBox extends StatelessWidget {
  const CodeBox(this.code, {super.key, this.strike = false, this.mono = true});
  final String code;
  final bool strike;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12)),
      child: SelectableText(code,
<<<<<<< Updated upstream
          style: TextStyle(
            fontFamily: mono ? 'monospace' : null,
            fontSize: mono ? 12 : 13.5,
=======
          maxLines: mono ? 3 : null,
          style: (mono ? const TextStyle(fontFamily: 'monospace') : GoogleFonts.quicksand()).copyWith(
            fontSize: mono ? 12 : 14,
>>>>>>> Stashed changes
            height: 1.5,
            color: strike ? p.ink3 : p.ink,
            decoration: strike ? TextDecoration.lineThrough : null,
          )),
    );
  }
}

/// Hàng chấm tròn chữ cái: xanh là "được".
class DotRow extends StatelessWidget {
  const DotRow({super.key, required this.names, required this.yes});
  final List<String> names;
  final List<bool> yes;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < names.length; i++)
          Tooltip(
            message: '${names[i]}: ${yes[i] ? 'được' : 'không'}',
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: yes[i] ? p.base(Tone.group) : p.surface3, shape: BoxShape.circle),
              child: Text(names[i].isEmpty ? '?' : names[i].characters.first.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: yes[i] ? p.onAccent : p.ink3)),
            ),
          ),
      ],
    );
  }
}

/// Nút tô màu theo sắc thái (xanh lá chốt, tím gợi ý, đỏ nguy hiểm…).
class ToneButton extends StatelessWidget {
  const ToneButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = Tone.klass,
    this.soft = false,
    this.small = false,
    this.expand = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Tone tone;
  final bool soft;
  final bool small;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final bg = soft ? p.soft(tone) : p.base(tone);
    final fg = soft ? p.strong(tone) : p.onAccent;
    final style = FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
<<<<<<< Updated upstream
      minimumSize: Size(expand ? double.infinity : 48, small ? 36 : 44),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18),
      textStyle: TextStyle(fontFamily: flowFont, fontWeight: FontWeight.w600, fontSize: small ? 13 : 14),
=======
      disabledBackgroundColor: p.surface3,
      disabledForegroundColor: p.ink3,
      minimumSize: Size(expand ? double.infinity : 48, small ? 38 : 50),
      padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
      textStyle: GoogleFonts.quicksand(fontWeight: FontWeight.w700, fontSize: small ? 13.5 : 15),
>>>>>>> Stashed changes
    );
    final b = icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: Text(label))
        : FilledButton.icon(onPressed: onPressed, style: style, icon: Icon(icon, size: 19), label: Text(label));
    return expand ? SizedBox(width: double.infinity, child: b) : b;
  }
}

/// Tiêu đề lớn trong thẻ.
class TitleL extends StatelessWidget {
  const TitleL(this.text, {super.key, this.margin = const EdgeInsets.symmetric(vertical: 4)});
  final String text;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Text(text, style: context.text.titleLarge),
      );
}

/// Chữ phụ nhỏ màu nhạt.
class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.size = 13, this.maxLines});
  final String text;
  final double size;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
<<<<<<< Updated upstream
      style: TextStyle(fontSize: size, color: context.flow.ink2, height: 1.4));
=======
      style: GoogleFonts.quicksand(fontSize: size, color: color ?? context.flow.ink2, height: 1.4));
}

/// Ô thống kê nhỏ (số lớn + nhãn).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.tone = Tone.klass, this.onTap});
  final String value;
  final String label;
  final Tone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final r = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: p.cardShadow),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: r, side: p.cardBorder),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: p.strong(tone),
                      fontFeatures: const [FontFeature.tabularFigures()])),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.ink2)),
            ]),
          ),
        ),
      ),
    );
  }
>>>>>>> Stashed changes
}

/// Hộp thông báo dưới đáy kèm "Hoàn tác".
void showFlowSnack(BuildContext context, String message, {String? action, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
  ));
}

/// Hộp xác nhận chuẩn.
Future<bool> confirmDialog(BuildContext context, String title,
    {String? message, String ok = 'Đồng ý', bool danger = false}) async {
  final p = context.flow;
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
        FilledButton(
          style:
              danger ? FilledButton.styleFrom(backgroundColor: p.base(Tone.alert), foregroundColor: p.onAccent) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r == true;
}

/// Đẩy một màn mới.
Future<T?> pushScreen<T>(BuildContext context, Widget screen) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => screen));

<<<<<<< Updated upstream
/// Danh sách cuộn chuẩn của mọi màn (lề 16, chừa chỗ cho FAB).
=======
/// Hiện dần và trượt nhẹ lên khi xuất hiện lần đầu (một lần, không lặp). [index] tạo độ trễ so le cho danh sách.
/// Không dùng hẹn giờ: độ trễ nằm trong đường cong; máy bật giảm chuyển động thì hiện ngay.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.offset = 16});
  final Widget child;
  final int index;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  static const _step = 55;
  static const _len = 420;
  late final int _delay = widget.index.clamp(0, 7) * _step;
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: _len + _delay));
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: Interval(_delay / (_len + _delay), 1, curve: Curves.easeOutCubic));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (_c.value == 0 && !_c.isAnimating) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        builder: (_, child) => Opacity(
          opacity: _t.value,
          child: Transform.translate(offset: Offset(0, (1 - _t.value) * widget.offset), child: child),
        ),
        child: widget.child,
      );
}

/// Danh sách cuộn chuẩn của mọi màn (lề 16, chừa chỗ cho nút nổi).
>>>>>>> Stashed changes
class FlowList extends StatelessWidget {
  const FlowList({super.key, required this.children, this.bottom = 108});
  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
        children: children,
      );
}

/// Đang tải và lỗi dùng chung.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key});
  final Object error;
  @override
  Widget build(BuildContext context) => EmptyState(
<<<<<<< Updated upstream
        icon: LucideIcons.circleAlert,
=======
        icon: AppIcons.circleAlert,
        sticker: Sticker.retryError,
>>>>>>> Stashed changes
        tone: Tone.alert,
        title: 'Có lỗi khi mở dữ liệu',
        message: '$error',
      );
}
