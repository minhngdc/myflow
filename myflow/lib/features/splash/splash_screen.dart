import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../widgets/mascot.dart';
import 'package:google_fonts/google_fonts.dart';

/// Màn chào. Nối tiếp màn chờ gốc của Android (cùng nền Ice Blue và cùng hình logo ở giữa) nên không bị nháy:
/// logo nhún và toả hai vòng sóng → chữ MyFlow trượt lên → bốn nhân vật N8 bật lên thành vòng cung rồi lơ lửng
/// → khẩu hiệu → chấm chờ. Gọi [onDone] khi phần chính chạy xong (khoảng 1,8 giây); nếu dữ liệu chưa nạp xong,
/// màn giữ khung cuối và chấm chờ tiếp tục nhảy. Máy bật giảm chuyển động thì hiện ngay khung cuối.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onDone});
  final VoidCallback? onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  /// Nhịp lặp nhẹ: nhân vật lơ lửng, vệt màu trôi, chấm chờ.
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        if (mounted) widget.onDone?.call();
      });
    } else {
      _loop.repeat();
      _c.forward().whenComplete(() => widget.onDone?.call());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    super.dispose();
  }

  double _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final dark = p.isDark;
    return Scaffold(
      backgroundColor: p.paper,
      body: AnimatedBuilder(
        animation: Listenable.merge([_c, _loop]),
        builder: (context, _) {
          final size = MediaQuery.sizeOf(context);
          final loop = _loop.value * 2 * math.pi;
          final pop = _iv(0, 0.32, Curves.elasticOut);
          final rise = _iv(0.22, 0.6);
          final word = _iv(0.3, 0.62);
          final tag = _iv(0.62, 0.95);
          final ring1 = _iv(0.05, 0.55, Curves.easeOut);
          final ring2 = _iv(0.2, 0.75, Curves.easeOut);
          return Stack(children: [
            // Vệt màu loang trôi chậm.
            _Glow(
                center: Offset(size.width * (0.85 + 0.04 * math.sin(loop)), size.height * 0.12),
                radius: size.width * 0.75,
                color: Brand.blue.withValues(alpha: dark ? 0.26 : 0.20)),
            _Glow(
                center: Offset(size.width * (0.1 + 0.05 * math.cos(loop)), size.height * 0.78),
                radius: size.width * 0.7,
                color: Brand.mint.withValues(alpha: dark ? 0.22 : 0.26)),
            _Glow(
                center: Offset(size.width * 0.78, size.height * (0.92 + 0.02 * math.sin(loop))),
                radius: size.width * 0.45,
                color: Brand.yellow.withValues(alpha: dark ? 0.14 : 0.30)),
            Center(
              child: Transform.translate(
                offset: Offset(0, -size.height * 0.07 * rise),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 220,
                    height: 190,
                    child: Stack(alignment: Alignment.center, children: [
                      for (final r in [ring1, ring2])
                        if (r > 0 && r < 1)
                          Container(
                            width: 120 + 170 * r,
                            height: 120 + 170 * r,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Brand.blue.withValues(alpha: 0.35 * (1 - r)), width: 2.5),
                            ),
                          ),
                      Transform.scale(
                        scale: 0.86 + 0.14 * pop,
                        child: Image.asset('assets/images/logo_mark.png', width: 150, semanticLabel: 'MyFlow'),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Opacity(
                    opacity: word,
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - word)),
                      child: Transform.scale(
                        scale: 0.92 + 0.08 * word,
                        child: Image.asset('assets/images/logo_word.png', width: 176, excludeFromSemantics: true),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Opacity(
                    opacity: tag,
                    child: Text('Không nhập, chụp là xếp.',
                        style: GoogleFonts.quicksand(fontSize: 15.5, fontWeight: FontWeight.w600, color: p.ink2)),
                  ),
                  const SizedBox(height: 18),
                  // Bốn nhân vật N8 bật lên thành vòng cung, rồi lơ lửng so le.
                  SizedBox(
                    height: 96,
                    // Khung hình đầu trên Android có thể rộng 0 → không để width âm.
                    width: math.max(0, math.min(size.width - 32, 340)).toDouble(),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < Kit.species.length; i++)
                          Builder(builder: (_) {
                            final t = _iv(0.4 + i * 0.08, 0.78 + i * 0.05, Curves.elasticOut);
                            final arc = (i == 0 || i == 3) ? 10.0 : 0.0;
                            final bob = 5 * math.sin(loop + i * 0.9) * _iv(0.8, 1);
                            return Opacity(
                              opacity: t.clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, arc + 40 * (1 - t) + bob),
                                child: Transform.rotate(
                                  angle: (i - 1.5) * 0.07,
                                  child: KitImage(Kit.portrait(Kit.species[i]), width: 76, height: 88),
                                ),
                              ),
                            );
                          }),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 42,
              child: Opacity(
                opacity: tag,
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        transform: Matrix4.translationValues(0, -5 * math.max(0, math.sin(loop * 1.5 - i * 0.8)), 0),
                        decoration: BoxDecoration(
                          color: [Brand.blue, Brand.mint, Brand.yellow][i],
                          shape: BoxShape.circle,
                        ),
                      ),
                  ]),
                  const SizedBox(height: 10),
                  Text('Hẹn nhóm không lộ lịch · lịch của bạn nằm trên máy',
                      textAlign: TextAlign.center, style: GoogleFonts.quicksand(fontSize: 12.5, color: p.ink3)),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Một vệt sáng tròn loang mềm (dải màu toả tròn, không viền).
class _Glow extends StatelessWidget {
  const _Glow({required this.center, required this.radius, required this.color});
  final Offset center;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) => Positioned(
        left: center.dx - radius,
        top: center.dy - radius,
        width: radius * 2,
        height: radius * 2,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
            ),
          ),
        ),
      );
}
