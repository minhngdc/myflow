import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Năm biểu cảm của Ghim (mục 7): mỗi biểu cảm gắn với một trạng thái app đã có.
enum GhimMood {
  /// Thong thả, vui: Hôm nay trống, Hộp duyệt về 0.
  happy,

  /// Nheo mắt đọc: đang đọc ảnh.
  read,

  /// Lo nhẹ: tuần nặng.
  worry,

  /// Động viên: chuỗi nghỉ hoặc đứt.
  cheer,

  /// Nháy mắt: nhắc rủ hội.
  wink,
}

/// Bật/tắt Ghim cho cả app (Cài đặt → Ghim). Tắt thì chỉ còn chữ.
class MascotScope extends InheritedWidget {
  const MascotScope({super.key, required this.enabled, required super.child});
  final bool enabled;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MascotScope>()?.enabled ?? true;

  @override
  bool updateShouldNotify(MascotScope old) => old.enabled != enabled;
}

/// Ghim: tờ giấy note vàng có góc gập và cái ghim đỏ, biểu cảm vẽ ngay trên mặt giấy.
/// Không phải tính năng: không có màn riêng, không nuôi, không tiền tệ; chỉ phản ánh trạng thái app.
/// Không đặt Ghim ở màn quyền riêng tư, mã chia sẻ, xoá dữ liệu.
class Ghim extends StatefulWidget {
  const Ghim({super.key, this.mood = GhimMood.happy, this.size = 56, this.animate = false});
  final GhimMood mood;
  final double size;

  /// Ghim lắc nhẹ (khi đang đọc). Tự tắt nếu máy bật giảm chuyển động.
  final bool animate;

  @override
  State<Ghim> createState() => _GhimState();
}

class _GhimState extends State<Ghim> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Ghim old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final on = widget.animate && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (on && _c == null) {
      _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
    } else if (!on && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!MascotScope.of(context)) return const SizedBox.shrink();
    final label = switch (widget.mood) {
      GhimMood.happy => 'Ghim đang vui',
      GhimMood.read => 'Ghim đang đọc',
      GhimMood.worry => 'Ghim hơi lo',
      GhimMood.cheer => 'Ghim động viên',
      GhimMood.wink => 'Ghim nháy mắt',
    };
    final paint = CustomPaint(
      size: Size.square(widget.size),
      painter: _GhimPainter(widget.mood, Theme.of(context).brightness == Brightness.dark),
    );
    final c = _c;
    return Semantics(
      label: label,
      image: true,
      child: c == null
          ? paint
          : AnimatedBuilder(
              animation: c,
              builder: (_, child) => Transform.rotate(
                angle: (Curves.easeInOut.transform(c.value) - 0.5) * 0.12,
                alignment: const Alignment(0, -0.68),
                child: child,
              ),
              child: paint,
            ),
    );
  }
}

class _GhimPainter extends CustomPainter {
  _GhimPainter(this.mood, this.dark);
  final GhimMood mood;
  final bool dark;

  static const _paper = Color(0xFFFFD966);
  static const _fold = Color(0xFFE0B020);
  static const _pin = Color(0xFFD9462F);
  static const _ink = Color(0xFF3A2E0B);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 120;
    canvas.save();
    canvas.scale(k, k);

    // Bóng mờ để Ghim nổi trên nền tối lẫn sáng.
    final shadow = Path()
      ..moveTo(18, 26)
      ..lineTo(106, 26)
      ..lineTo(106, 90)
      ..lineTo(82, 114)
      ..lineTo(18, 114)
      ..close();
    canvas.drawPath(
        shadow,
        Paint()
          ..color = Colors.black.withValues(alpha: dark ? 0.35 : 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    final body = Path()
      ..moveTo(16, 22)
      ..lineTo(104, 22)
      ..lineTo(104, 86)
      ..lineTo(80, 110)
      ..lineTo(16, 110)
      ..close();
    canvas.drawPath(body, Paint()..color = _paper);
    final fold = Path()
      ..moveTo(80, 110)
      ..lineTo(80, 86)
      ..lineTo(104, 86)
      ..close();
    canvas.drawPath(fold, Paint()..color = _fold);

    canvas.drawCircle(const Offset(60, 20), 8, Paint()..color = _pin);
    canvas.drawCircle(const Offset(57.5, 17.5), 2.4, Paint()..color = Colors.white.withValues(alpha: 0.55));

    final stroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = _ink;
    void dots() {
      canvas.drawCircle(const Offset(49, 60), 4, fill);
      canvas.drawCircle(const Offset(71, 60), 4, fill);
    }

    // q: đường cong bậc hai, toạ độ tương đối như trong SVG.
    Path q(double x, double y, double cx, double cy, double dx, double dy) =>
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + cx, y + cy, x + dx, y + dy);

    switch (mood) {
      case GhimMood.happy:
        canvas.drawPath(q(44, 58, 6, -8, 12, 0), stroke);
        canvas.drawPath(q(64, 58, 6, -8, 12, 0), stroke);
        canvas.drawPath(q(48, 70, 12, 12, 24, 0), stroke);
        _blush(canvas);
      case GhimMood.read:
        canvas.drawLine(const Offset(42, 60), const Offset(56, 60), stroke);
        canvas.drawLine(const Offset(64, 60), const Offset(78, 60), stroke);
        canvas.drawLine(const Offset(54, 74), const Offset(66, 74), stroke);
        final dash = Paint()
          ..color = const Color(0xFF2F5FD0)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (var x = 26.0; x < 94; x += 8) {
          canvas.drawLine(Offset(x, 46), Offset(math.min(x + 3, 94), 46), dash);
        }
      case GhimMood.worry:
        canvas.drawLine(const Offset(41, 47), const Offset(54, 43), stroke);
        canvas.drawLine(const Offset(79, 47), const Offset(66, 43), stroke);
        final m = Path()
          ..moveTo(50, 76)
          ..quadraticBezierTo(55, 71, 60, 76)
          ..quadraticBezierTo(65, 81, 70, 76);
        canvas.drawPath(m, stroke);
        dots();
      case GhimMood.cheer:
        canvas.drawPath(q(43, 49, 6, -4, 12, 0), stroke);
        canvas.drawPath(q(65, 49, 6, -4, 12, 0), stroke);
        canvas.drawPath(q(52, 72, 8, 6, 16, 0), stroke);
        dots();
        _blush(canvas);
      case GhimMood.wink:
        canvas.drawCircle(const Offset(49, 60), 4, fill);
        canvas.drawPath(q(65, 60, 6, -7, 12, 0), stroke);
        final mouth = Path()
          ..moveTo(50, 68)
          ..quadraticBezierTo(60, 82, 70, 68)
          ..close();
        canvas.drawPath(mouth, fill);
        canvas.drawPath(mouth, stroke);
        _blush(canvas);
    }
    canvas.restore();
  }

  void _blush(Canvas canvas) {
    final p = Paint()..color = const Color(0xFFF29A7E).withValues(alpha: 0.55);
    canvas.drawOval(const Rect.fromLTWH(30, 66, 11, 6), p);
    canvas.drawOval(const Rect.fromLTWH(79, 66, 11, 6), p);
  }

  @override
  bool shouldRepaint(_GhimPainter old) => old.mood != mood || old.dark != dark;
}

/// Ghim kèm một câu ngắn. Chữ luôn đi kèm biểu cảm; giọng rủ, không trách.
class GhimSays extends StatelessWidget {
  const GhimSays({
    super.key,
    required this.mood,
    required this.text,
    this.sub,
    this.size = 52,
    this.trailing,
    this.animate = false,
  });
  final GhimMood mood;
  final String text;
  final String? sub;
  final double size;
  final Widget? trailing;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final show = MascotScope.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      if (show) ...[Ghim(mood: mood, size: size, animate: animate), const SizedBox(width: 12)],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink, height: 1.3)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: TextStyle(fontFamily: flowBodyFont, fontSize: 13, color: p.ink2, height: 1.4)),
          ],
        ]),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ]);
  }
}
