import 'package:flutter/material.dart';

import '../../core/theme.dart';
<<<<<<< Updated upstream
=======
import '../widgets/mascot.dart';
import 'package:google_fonts/google_fonts.dart';
>>>>>>> Stashed changes

/// Màn chào: logo, khẩu hiệu và các mảng màu thương hiệu ở góc.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
<<<<<<< Updated upstream
      body: Stack(
        children: [
          Positioned(top: -70, right: -60, child: _Blob(190, Brand.blue.withValues(alpha: dark ? 0.35 : 0.22))),
          Positioned(top: 40, right: 30, child: _Blob(70, Brand.yellow.withValues(alpha: dark ? 0.55 : 0.85))),
          Positioned(bottom: 90, left: -70, child: _Blob(190, Brand.blue.withValues(alpha: dark ? 0.35 : 0.22))),
          Positioned(bottom: -50, right: -30, child: _Blob(190, Brand.yellow.withValues(alpha: dark ? 0.55 : 0.85))),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/images/logo.png', width: 220, semanticLabel: 'MyFlow'),
                const SizedBox(height: 12),
                Text('Organize your life, your way.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Brand.slate)),
              ],
            ),
          ),
        ],
=======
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
                    width: math.min(size.width - 32, 340),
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
>>>>>>> Stashed changes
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
