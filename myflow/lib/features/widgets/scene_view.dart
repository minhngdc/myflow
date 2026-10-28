import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_icons.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import '../../domain/scene_state.dart';
import 'mascot.dart';

/// Ảnh cảnh của một nền khung N8.
String sceneAsset(SceneBg bg) => Kit.scene(switch (bg) {
      SceneBg.desk => 'desk',
      SceneBg.office => 'office',
      SceneBg.room => 'bedroom',
      SceneBg.cafe => 'coffee_shop',
      SceneBg.beach => 'beach',
      SceneBg.mountain => 'da_lat_mountains',
      SceneBg.city => 'city',
      SceneBg.library => 'library',
      SceneBg.park => 'park',
      SceneBg.autumn => 'autumn',
      SceneBg.winter => 'winter',
      SceneBg.abstract => 'gradient',
    });

/// Tư thế nhân vật cho một trạng thái (bảng ở V15 mục 7). Chiến có chuyến đi trong 7 ngày thì "Chiến và mơ";
/// chuyến đi đang diễn ra thì đi chơi, sắp tới thì xách vali.
N8Pose poseForMood(SceneMood m, {bool dream = false, bool tripOngoing = false}) => switch (m) {
      SceneMood.reading => N8Pose.reading,
      SceneMood.night => N8Pose.sleep,
      SceneMood.trip => tripOngoing ? N8Pose.outing : N8Pose.trip,
      SceneMood.busy => dream ? N8Pose.battleDream : N8Pose.battle,
      SceneMood.meetup => N8Pose.meetup,
      SceneMood.chill => N8Pose.relaxed,
      SceneMood.normal => N8Pose.idle,
      SceneMood.celebrate || SceneMood.milestone => N8Pose.celebrate,
    };

/// Tư thế theo kết quả của [SceneEngine] tại [now].
N8Pose poseOfResult(SceneResult r, DateTime now) => poseForMood(
      r.mood,
      dream: r.dream != null,
      tripOngoing: r.trip != null && !r.trip!.start.isAfter(now) && r.trip!.end.isAfter(now),
    );

/// Khung cảnh tuần N8 (tỉ lệ 2:1): cảnh nền và nhân vật ghép riêng hai lớp nên nhân vật không bị cắt dính vào nền.
/// Đổi trạng thái thì nhân vật bật vào chỗ (350–500 ms); khi rảnh chỉ thở rất nhẹ; chạm thì nhún một cái.
/// Máy bật giảm chuyển động: đứng yên hoàn toàn (A17).
class N8Scene extends StatefulWidget {
  const N8Scene({
    super.key,
    required this.bg,
    required this.pose,
    this.species,
    this.say,
    this.badge,
    this.onTap,
    this.radius = 24,
    this.animate = true,
    this.semanticLabel,
  });
  final SceneBg bg;
  final N8Pose pose;
  final String? species;

  /// Câu ngắn của nhân vật (rỗng thì không có bong bóng).
  final String? say;

  /// Nhãn nhỏ góc dưới trái (trạng thái, "Xem thử").
  final Widget? badge;
  final VoidCallback? onTap;
  final double radius;
  final bool animate;
  final String? semanticLabel;

  @override
  State<N8Scene> createState() => _N8SceneState();
}

class _N8SceneState extends State<N8Scene> with TickerProviderStateMixin {
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  late final AnimationController _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (widget.animate && !_reduce) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _breath.stop();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    _hop.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.selectionClick();
    if (!_reduce && widget.animate) _hop.forward(from: 0);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sp = widget.species ?? MascotScope.speciesOf(context);
    final r = BorderRadius.circular(widget.radius);
    final dur = Duration(milliseconds: _reduce ? 0 : 450);
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        onTap: widget.onTap == null ? null : _tap,
        child: AspectRatio(
          aspectRatio: 2,
          child: ClipRRect(
            borderRadius: r,
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              final h = c.maxHeight;
              // Nhân vật đứng bên trái, cao khoảng 4/5 khung; lời thoại và nhãn trạng thái ở bên phải.
              final charSize = h * 0.82;
              final left = w * 0.05;
              final night = widget.pose == N8Pose.sleep;
              return Stack(fit: StackFit.expand, children: [
                AnimatedSwitcher(
                  duration: dur,
                  child:
                      KitImage(sceneAsset(widget.bg), key: ValueKey(widget.bg), width: w, height: h, fit: BoxFit.cover),
                ),
                // Bóng đổ mềm dưới chân nhân vật.
                // Đêm: phủ màu đêm lên căn phòng, nhân vật vẫn sáng.
                if (night) ...[
                  const Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Color(0x8C1B2340)))),
                  Positioned(left: w * 0.58, top: h * 0.12, child: const _Moon(size: 22)),
                  for (final (x, y, r) in const [
                    (0.70, 0.30, 2.0),
                    (0.82, 0.16, 1.6),
                    (0.92, 0.36, 2.2),
                    (0.50, 0.40, 1.4)
                  ])
                    Positioned(
                      left: w * x,
                      top: h * y,
                      child: Container(
                          width: r * 2,
                          height: r * 2,
                          decoration: const BoxDecoration(color: Color(0xFFFFF3C4), shape: BoxShape.circle)),
                    ),
                ],
                Positioned(
                  left: left + charSize * 0.18,
                  bottom: h * 0.035,
                  width: charSize * 0.64,
                  height: h * 0.07,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: RadialGradient(colors: [Colors.black.withValues(alpha: 0.18), Colors.transparent]),
                    ),
                  ),
                ),
                Positioned(
                  left: left,
                  bottom: h * 0.02,
                  width: charSize,
                  height: charSize,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_breath, _hop]),
                    builder: (_, child) {
                      final b = Curves.easeInOut.transform(_breath.value);
                      final t = _hop.value;
                      final hop = math.sin(math.min(t / 0.8, 1) * math.pi);
                      // Chạm đất thì nén nhẹ rồi bật lại.
                      final squash = t > 0.8 ? math.sin((t - 0.8) / 0.2 * math.pi) * 0.05 : 0.0;
                      return Transform.translate(
                        offset: Offset(0, -hop * h * 0.09),
                        child: Transform.scale(
                          alignment: Alignment.bottomCenter,
                          scaleY: 1 + 0.012 * b - squash,
                          scaleX: 1 - 0.006 * b + squash * 0.6,
                          child: child,
                        ),
                      );
                    },
                    child: AnimatedSwitcher(
                      duration: dur,
                      switchInCurve: Curves.easeOutBack,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(
                          alignment: Alignment.bottomCenter,
                          scale: Tween(begin: 0.85, end: 1.0).animate(a),
                          child: child,
                        ),
                      ),
                      child: KitImage(Kit.mascot(sp, widget.pose),
                          key: ValueKey('$sp${widget.pose.name}'), width: charSize, height: charSize),
                    ),
                  ),
                ),
                if ((widget.say ?? '').isNotEmpty)
                  Positioned(
                    right: w * 0.045,
                    top: h * 0.08,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: w * 0.5),
                      child: AnimatedSwitcher(
                        duration: dur,
                        transitionBuilder: (c, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                              position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(a), child: c),
                        ),
                        child: SpeechBubble(widget.say!, key: ValueKey(widget.say)),
                      ),
                    ),
                  ),
                if (widget.badge != null) Positioned(right: 10, bottom: 10, child: widget.badge!),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// Bong bóng lời thoại kiểu truyện tranh: nền kem, viền nâu, đuôi ở góc dưới trái (chỉ về nhân vật).
class SpeechBubble extends StatelessWidget {
  const SpeechBubble(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF6),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(14),
            topRight: Radius.circular(14),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(14),
          ),
          border: Border.all(color: const Color(0xFF3B2A20), width: 1.4),
          boxShadow: const [BoxShadow(color: Color(0x263B2A20), offset: Offset(0, 2))],
        ),
        child: Text(text,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, height: 1.3, color: Color(0xFF2A2018))),
      );
}

/// Trăng lưỡi liềm cho cảnh đêm.
class _Moon extends StatelessWidget {
  const _Moon({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MoonPainter());
}

class _MoonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final full = Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final bite = Path()..addOval(Rect.fromCircle(center: Offset(r * 1.55, r * 0.75), radius: r * 0.9));
    canvas.drawPath(Path.combine(PathOperation.difference, full, bite), Paint()..color = const Color(0xFFFFF3C4));
  }

  @override
  bool shouldRepaint(_MoonPainter old) => false;
}

/// Nhãn nhỏ trên khung cảnh: trạng thái và gợi ý chạm "Vì sao?".
class SceneBadge extends StatelessWidget {
  const SceneBadge({super.key, required this.label, this.icon, this.trailing, this.preview = false});
  final String label;
  final IconData? icon;
  final String? trailing;
  final bool preview;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
        decoration: BoxDecoration(
          color: preview ? const Color(0xE6643FB5) : const Color(0xD9192540),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: Colors.white), const SizedBox(width: 5)],
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
          if (trailing != null) ...[
            Container(
              width: 3,
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: const BoxDecoration(color: Colors.white70, shape: BoxShape.circle),
            ),
            Text(trailing!,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xE6FFFFFF))),
            const Icon(AppIcons.chevronRight, size: 13, color: Color(0xE6FFFFFF)),
          ],
        ]),
      );
}

/// Chọn bạn đồng hành: nhân vật (4) và Nền nhà (8 cảnh). Chọn một lần, sửa lại được; không mở khoá, không tiền tệ.
/// Nền nhà chỉ đổi căn phòng sau nhân vật; hình nền toàn app chỉnh riêng ở Giao diện.
class CompanionPicker extends StatelessWidget {
  const CompanionPicker({
    super.key,
    required this.species,
    required this.home,
    required this.onSpecies,
    required this.onHome,
    this.previewScene = true,
  });
  final String species;
  final String home;
  final ValueChanged<String> onSpecies;
  final ValueChanged<String> onHome;
  final bool previewScene;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 6),
          child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.ink2)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (previewScene) ...[
        N8Scene(
          bg: homeBg(home),
          pose: N8Pose.idle,
          species: species,
          say: 'Chào bạn! Mình ở đây nè.',
          semanticLabel: 'Xem trước ${Kit.speciesNames[species]} trong ${Kit.homeName(home)}',
        ),
        const SizedBox(height: 14),
      ],
      label('Nhân vật'),
      Row(children: [
        for (final sp in Kit.species)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: sp == Kit.species.last ? 0 : 8),
              child: PickTile(
                selected: species == sp,
                label: Kit.speciesNames[sp]!,
                onTap: () => onSpecies(sp),
                child: Column(children: [
                  AnimatedScale(
                    scale: species == sp ? 1.08 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: KitImage(Kit.portrait(sp), width: 58, height: 58),
                  ),
                  const SizedBox(height: 4),
                  Text(Kit.speciesNames[sp]!,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.ink)),
                ]),
              ),
            ),
          ),
      ]),
      label('Nền nhà · chỉ trong khung cảnh'),
      SizedBox(
        height: 92,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: Kit.homeScenes.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final s = Kit.homeScenes[i];
            final on = Kit.normHome(home) == s.id;
            return Semantics(
              button: true,
              selected: on,
              label: 'Nền nhà ${s.name}',
              child: GestureDetector(
                onTap: () => onHome(s.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 132,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: on ? p.base(Tone.klass) : Colors.transparent, width: 2.5),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(fit: StackFit.expand, children: [
                      KitImage(s.asset, width: 132, height: 80, fit: BoxFit.cover),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          margin: const EdgeInsets.all(5),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(8)),
                          child: Text(s.name,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

/// Ô chọn có viền nổi khi được chọn.
class PickTile extends StatelessWidget {
  const PickTile({super.key, required this.selected, required this.onTap, required this.child, this.label});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: selected ? p.cardShadow : null,
        ),
        child: Material(
          color: selected ? p.soft(Tone.klass) : p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: selected ? p.base(Tone.klass) : p.line, width: selected ? 2 : 1),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: child),
          ),
        ),
      ),
    );
  }
}
