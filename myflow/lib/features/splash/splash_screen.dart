import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Màn chào: logo, khẩu hiệu và các mảng màu thương hiệu ở góc.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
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
