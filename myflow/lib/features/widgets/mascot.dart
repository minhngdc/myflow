import 'package:flutter/material.dart';

import '../../core/kit.dart';
import '../../core/theme.dart';
import 'package:google_fonts/google_fonts.dart';

/// Biểu cảm của avatar đồng hành ở các màn phụ (V15 mục 7): mỗi biểu cảm gắn với một trigger có thật,
/// không "ốm", không đói, không bị phạt. Khung cảnh tuần đầy đủ nằm ở [N8Scene].
enum CompanionMood {
  /// Bình thường: không có việc đáng chú ý.
  happy,

  /// Đang đọc ảnh (OCR).
  read,

  /// Hơi chú ý, không hoảng: hai buổi sát nhau hoặc trùng, tuần nặng.
  worry,

  /// Vui: duyệt xong, nhóm tìm được giờ.
  cheer,

  /// Chào, gợi ý nhẹ.
  wink,
}

N8Pose poseOfMood(CompanionMood m) => switch (m) {
      CompanionMood.happy => N8Pose.idle,
      CompanionMood.read => N8Pose.reading,
      CompanionMood.worry => N8Pose.battle,
      CompanionMood.cheer => N8Pose.celebrate,
      CompanionMood.wink => N8Pose.portrait,
    };

/// Nhân vật người dùng chọn (mèo, cún, bạn nam, bạn nữ) cho cả app và ảnh đại diện tròn; tắt được trong Cài đặt,
/// tắt thì chỉ còn chữ.
class MascotScope extends InheritedWidget {
  const MascotScope({
    super.key,
    required this.enabled,
    this.species = 'cat',
    this.avatar = 'cat',
    required super.child,
  });
  final bool enabled;
  final String species;
  final String avatar;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MascotScope>()?.enabled ?? true;

  static MascotScope? scopeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MascotScope>();

  static String speciesOf(BuildContext context) => scopeOf(context)?.species ?? 'cat';

  @override
  bool updateShouldNotify(MascotScope old) => old.enabled != enabled || old.species != species || old.avatar != avatar;
}

/// Ảnh PNG trong bộ hình, giải mã đúng cỡ hiển thị (ảnh gốc 512 px) để nhẹ bộ nhớ.
class KitImage extends StatelessWidget {
  const KitImage(this.asset, {super.key, this.width, this.height, this.fit = BoxFit.contain, this.semanticLabel});
  final String asset;
  final double? width;
  final double? height;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    final w = width ?? height;
    return Image.asset(
      asset,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: w == null ? null : (w * dpr).round().clamp(32, 1200),
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      errorBuilder: (_, __, ___) => SizedBox(width: width, height: height),
    );
  }
}

/// Nhân vật N8 ở một tư thế (ô vuông).
class N8Image extends StatelessWidget {
  const N8Image(this.pose, {super.key, this.size = 56, this.species});
  final N8Pose pose;
  final double size;

  /// Mặc định là nhân vật đang chọn.
  final String? species;

  @override
  Widget build(BuildContext context) {
    final sp = species ?? MascotScope.speciesOf(context);
    return KitImage(Kit.mascot(sp, pose), width: size, height: size);
  }
}

/// Avatar đồng hành ở các màn phụ: một nhân vật duy nhất. Đổi biểu cảm thì nhún nhẹ vào chỗ; đứng yên khi máy bật
/// giảm chuyển động (A17).
class Companion extends StatelessWidget {
  const Companion({super.key, this.mood = CompanionMood.happy, this.size = 56, this.animate = true, this.species});
  final CompanionMood mood;
  final double size;
  final bool animate;
  final String? species;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final img = N8Image(poseOfMood(mood), size: size, species: species);
    if (!animate || reduce) return ExcludeSemantics(child: img);
    return ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => FadeTransition(
            opacity: a, child: ScaleTransition(scale: Tween(begin: 0.82, end: 1.0).animate(a), child: c)),
        child: KeyedSubtree(key: ValueKey('${species ?? ''}${mood.name}'), child: img),
      ),
    );
  }
}

/// Sticker trạng thái (đang xử lý, thành công, không có dữ liệu…) theo nhân vật đang chọn. Xuất hiện bằng một cú
/// "bật" nhẹ một lần, không lặp; không thay chữ thông báo (luôn đi kèm câu chữ).
class KitSticker extends StatefulWidget {
  const KitSticker(this.sticker, {super.key, this.size = 120, this.species, this.pop = true});
  final Sticker sticker;
  final double size;
  final String? species;
  final bool pop;

  @override
  State<KitSticker> createState() => _KitStickerState();
}

class _KitStickerState extends State<KitSticker> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: widget.pop ? 0 : 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sp = widget.species ?? MascotScope.speciesOf(context);
    final img = KitImage(Kit.sticker(sp, widget.sticker), width: widget.size, height: widget.size);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final t = _c.value;
          return Opacity(
            opacity: Curves.easeOut.transform((t * 1.6).clamp(0, 1)),
            child: Transform.scale(scale: 0.6 + 0.4 * Curves.elasticOut.transform(t), child: child),
          );
        },
        child: img,
      ),
    );
  }
}

/// Icon minh hoạ PNG (lịch, việc, giọng nói, OCR…). Chỉ dùng ở chỗ minh hoạ; icon thao tác là Font Awesome.
/// Ảnh gốc 240×216 tách từ catalog còn dính mép chữ nhãn ở đáy: chỉ hiện phần ô màu phía trên và bo góc lại.
class KitIcon extends StatelessWidget {
  const KitIcon(this.name, {super.key, this.size = 32});
  final String name;

  /// Bề rộng ô; chiều cao theo tỉ lệ phần ô màu.
  final double size;

  static const _imageRatio = 216 / 240;
  static const _keep = 0.94;

  @override
  Widget build(BuildContext context) {
    final h = size * _imageRatio;
    return SizedBox(
      width: size,
      height: h * _keep,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: h,
          minHeight: h,
          child: KitImage(Kit.icon(name), width: size, height: h, fit: BoxFit.fill),
        ),
      ),
    );
  }
}

/// Ảnh đại diện tròn của bạn (một trong 16 avatar), viền trắng mảnh.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, this.size = 36, this.avatar, this.ring = true});
  final double size;
  final String? avatar;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final id = avatar ?? MascotScope.scopeOf(context)?.avatar ?? 'cat';
    return RoundAvatar(Kit.avatar(id), size: size, ring: ring);
  }
}

/// Avatar tròn của thành viên nhóm: cố định theo tên.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar(this.name, {super.key, this.size = 36, this.ring = false});
  final String name;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) =>
      Semantics(label: name, child: RoundAvatar(Kit.avatar(Kit.avatarFor(name)), size: size, ring: ring));
}

class RoundAvatar extends StatelessWidget {
  const RoundAvatar(this.asset, {super.key, this.size = 36, this.ring = true});
  final String asset;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring ? (size * 0.05).clamp(1.5, 3) : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.surface,
        boxShadow:
            ring ? [BoxShadow(color: p.ink.withValues(alpha: 0.12), blurRadius: 6, offset: const Offset(0, 2))] : null,
      ),
      child: ClipOval(child: KitImage(asset, width: size, height: size, fit: BoxFit.cover)),
    );
  }
}

/// Avatar kèm tối đa một câu ngắn. Giọng nhẹ, không trách.
class CompanionSays extends StatelessWidget {
  const CompanionSays({
    super.key,
    this.mood = CompanionMood.happy,
    required this.text,
    this.sub,
    this.size = 52,
    this.trailing,
  });
  final CompanionMood mood;
  final String text;
  final String? sub;
  final double size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final show = MascotScope.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      if (show) ...[Companion(mood: mood, size: size), const SizedBox(width: 12)],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink, height: 1.3)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: GoogleFonts.quicksand(fontSize: 13, color: p.ink2, height: 1.4)),
          ],
        ]),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ]);
  }
}

/// Nội dung thanh thông báo có sticker nhỏ bên trái (đã nhận lịch, xong việc…). Tắt avatar thì chỉ còn chữ.
class StickerSnackContent extends StatelessWidget {
  const StickerSnackContent({super.key, required this.sticker, required this.message});
  final Sticker sticker;
  final String message;

  @override
  Widget build(BuildContext context) {
    if (!MascotScope.of(context)) return Text(message);
    return Row(children: [
      KitSticker(sticker, size: 36),
      const SizedBox(width: 10),
      Expanded(child: Text(message)),
    ]);
  }
}
