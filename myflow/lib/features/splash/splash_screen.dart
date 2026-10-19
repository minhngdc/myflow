import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Màn chào: hình logo bật lên, chữ MyFlow trượt vào, khẩu hiệu hiện sau. Nối tiếp màn chờ gốc của Android
/// (cùng nền Ice Blue và cùng hình logo) nên không bị nháy trắng. Gọi [onDone] khi chạy xong hoạt ảnh.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onDone});
  final VoidCallback? onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() => widget.onDone?.call());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mark = _iv(0, 0.55, Curves.elasticOut);
    final markFade = _iv(0, 0.25);
    final word = _iv(0.3, 0.7);
    final tag = _iv(0.55, 0.95);
    final blobs = _iv(0, 1, Curves.easeInOut);
    return Scaffold(
      backgroundColor: p.paper,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final drift = 14 * blobs.value;
          return Stack(children: [
            Positioned(
                top: -80 + drift, right: -70, child: _Blob(220, Brand.blue.withValues(alpha: dark ? 0.22 : 0.14))),
            Positioned(
                top: 70 - drift / 2, right: 36, child: _Blob(56, Brand.yellow.withValues(alpha: dark ? 0.5 : 0.8))),
            Positioned(
                bottom: 120 - drift, left: -80, child: _Blob(200, Brand.blue.withValues(alpha: dark ? 0.22 : 0.12))),
            Positioned(
                bottom: -60 + drift / 2,
                right: -40,
                child: _Blob(180, Brand.mint.withValues(alpha: dark ? 0.3 : 0.35))),
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Opacity(
                  opacity: markFade.value,
                  child: Transform.scale(
                    scale: 0.6 + 0.4 * mark.value,
                    child: Image.asset('assets/images/logo_mark.png', width: 150, semanticLabel: 'MyFlow'),
                  ),
                ),
                const SizedBox(height: 18),
                Opacity(
                  opacity: word.value,
                  child: Transform.translate(
                    offset: Offset(0, 16 * (1 - word.value)),
                    child: Image.asset('assets/images/logo_word.png', width: 170, excludeFromSemantics: true),
                  ),
                ),
                const SizedBox(height: 14),
                Opacity(
                  opacity: tag.value,
                  child: Text('Không nhập, chụp là xếp.',
                      style: TextStyle(
                          fontFamily: flowBodyFont, fontSize: 15.5, fontWeight: FontWeight.w600, color: p.ink2)),
                ),
              ]),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 36,
              child: Opacity(
                opacity: tag.value,
                child: Text('Hẹn nhóm không lộ lịch · chạy trên máy',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: flowBodyFont, fontSize: 12.5, color: p.ink3)),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob(this.size, this.color);
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}
