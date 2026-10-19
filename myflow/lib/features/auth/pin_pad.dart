import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/app_lock.dart';
import '../../core/theme.dart';

/// Bàn phím số và 4 chấm mã PIN. Gọi [onCompleted] khi đủ số; rung và xoá khi nhập sai.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onCompleted, this.error, this.errorTick = 0});
  final ValueChanged<String> onCompleted;
  final String? error;

  /// Tăng mỗi lần nhập sai để rung lại cả khi [error] giữ nguyên chữ.
  final int errorTick;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  void clear() => setState(() => _pin = '');

  @override
  void didUpdateWidget(covariant PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.error != null && (widget.error != oldWidget.error || widget.errorTick != oldWidget.errorTick)) {
      HapticFeedback.heavyImpact();
      // Xoá ngay để người dùng gõ lại được liền, không phải chờ hết rung.
      _pin = '';
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _tap(String d) {
    if (_pin.length >= AppLock.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
    if (_pin.length == AppLock.length) {
      final v = _pin;
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        widget.onCompleted(v);
      });
    }
  }

  void _back() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget key(String label, {VoidCallback? onTap, Widget? child, String? semantics}) => Semantics(
          button: true,
          label: semantics ?? label,
          child: SizedBox(
            width: 76,
            height: 64,
            child: Material(
              color: child == null ? p.surface2 : Colors.transparent,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onTap,
                child: Center(
                  child: child ??
                      Text(label,
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedBuilder(
        animation: _shake,
        builder: (context, child) => Transform.translate(
            offset: Offset(math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value), 0), child: child),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < AppLock.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.symmetric(horizontal: 9),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _pin.length
                    ? (widget.error != null ? p.base(Tone.alert) : p.base(Tone.klass))
                    : Colors.transparent,
                border: Border.all(color: i < _pin.length ? Colors.transparent : p.ink3, width: 1.6),
              ),
            ),
        ]),
      ),
      SizedBox(
        height: 34,
        child: Center(
          child: widget.error == null
              ? null
              : Text(widget.error!,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.strong(Tone.alert))),
        ),
      ),
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final d in row)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: key(d, onTap: () => _tap(d))),
          ]),
        ),
      Row(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: SizedBox(width: 76, height: 64)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: key('0', onTap: () => _tap('0'))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: key('',
              onTap: _back, semantics: 'Xoá số vừa nhập', child: Icon(LucideIcons.delete, color: p.ink2, size: 26)),
        ),
      ]),
    ]);
  }
}
