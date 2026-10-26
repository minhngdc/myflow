import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../state/providers.dart';
import 'ui.dart';

/// Hình nền toàn app (V15 mục 7.1): áp dụng cho appbar, nền của các tab, màn con và cài đặt; thẻ nội dung luôn giữ
/// bề mặt đặc để đọc rõ. Hoàn toàn độc lập với Nền nhà của mascot (chỉ đổi trong khung cảnh N8).
/// Giá trị lưu: `preset:id`, `asset:id` (ảnh trong assets/themes) hoặc `file:đường-dẫn` (ảnh của bạn).

/// Nền dải màu vẽ bằng code (không cần ảnh): một màu nền và ba vệt màu loang.
class WallpaperPreset {
  const WallpaperPreset(this.id, this.name, this.light, this.dark);
  final String id;
  final String name;

  /// [nền, vệt trên trái, vệt trên phải, vệt dưới trái].
  final List<Color> light;
  final List<Color> dark;

  String get value => 'preset:$id';
}

const wallpaperPresets = <WallpaperPreset>[
  WallpaperPreset('paper', 'Giấy trắng', [Color(0xFFF5F8FF), Color(0xFFE4EEFF), Color(0xFFF5F8FF), Color(0xFFF5F8FF)],
      [Color(0xFF0E1726), Color(0xFF15294A), Color(0xFF0E1726), Color(0xFF0E1726)]),
  WallpaperPreset('sky', 'Bầu trời', [Color(0xFFEEF5FF), Color(0xFFC4E2FF), Color(0xFFDCD6FF), Color(0xFFCDF1EA)],
      [Color(0xFF0E1726), Color(0xFF173A62), Color(0xFF2A2458), Color(0xFF0F3B37)]),
  WallpaperPreset('forest', 'Đồi xanh', [Color(0xFFEEF8F2), Color(0xFFC2EAD5), Color(0xFFDCF1C8), Color(0xFFC6E8F0)],
      [Color(0xFF0F1A16), Color(0xFF173E30), Color(0xFF283A1C), Color(0xFF12343A)]),
  WallpaperPreset('sunset', 'Chiều ấm', [Color(0xFFFFF5EE), Color(0xFFFFDAC6), Color(0xFFFFEBBE), Color(0xFFF8D3E3)],
      [Color(0xFF1A1210), Color(0xFF4A2A1E), Color(0xFF3D3116), Color(0xFF3D1F2F)]),
  WallpaperPreset('lilac', 'Oải hương', [Color(0xFFF5F1FF), Color(0xFFDED1FF), Color(0xFFF4D7F1), Color(0xFFD2E2FF)],
      [Color(0xFF13111C), Color(0xFF2F2554), Color(0xFF3C203B), Color(0xFF1C2B4D)]),
];

/// Ảnh có sẵn trong app (assets/themes: nén từ assets/background, cạnh ngắn khoảng 1080 px).
class ThemeImage {
  const ThemeImage(this.id, this.name);
  final String id;
  final String name;

  String get asset => 'assets/themes/$id.jpg';
  String get value => 'asset:$id';
}

const themeImages = <ThemeImage>[
  ThemeImage('ho_nui', 'Hồ núi'),
  ThemeImage('oai_huong', 'Oải hương'),
  ThemeImage('binh_minh_tuyet', 'Bình minh tuyết'),
  ThemeImage('loi_xuan', 'Lối xuân'),
  ThemeImage('ho_ngoc', 'Hồ ngọc'),
  ThemeImage('hoang_hon_nui', 'Hoàng hôn'),
  ThemeImage('thac_rung', 'Thác rừng'),
  ThemeImage('rung_thong', 'Rừng thông'),
  ThemeImage('dinh_tuyet', 'Đỉnh tuyết'),
  ThemeImage('rung_thu', 'Rừng thu'),
  ThemeImage('hoa_dai', 'Hoa dại'),
  ThemeImage('da_do', 'Đá đỏ'),
  ThemeImage('day_nui_tuyet', 'Dãy núi tuyết'),
];

/// Ba mức rõ của ảnh nền: lớp đệm càng dày, chữ trên nền càng dễ đọc.
const wallpaperDims = {'soft': 'Dịu', 'medium': 'Vừa', 'vivid': 'Rõ'};

WallpaperPreset? presetOf(String? value) {
  if (value == null || !value.startsWith('preset:')) return null;
  for (final h in wallpaperPresets) {
    if (h.value == value) return h;
  }
  return null;
}

/// Tên hiển thị của một lựa chọn nền.
String wallpaperName(String? value) {
  final pr = presetOf(value);
  if (pr != null) return pr.name;
  for (final t in themeImages) {
    if (t.value == value) return t.name;
  }
  return (value ?? '').startsWith('file:') ? 'Ảnh của bạn' : wallpaperPresets[1].name;
}

/// Ảnh (có sẵn hoặc tự chọn); null với preset, giá trị rỗng hay file đã mất.
ImageProvider? coverProvider(String? value, {int? cacheWidth}) {
  if (value == null || value.isEmpty) return null;
  ImageProvider? img;
  if (value.startsWith('asset:')) {
    img = AssetImage('assets/themes/${value.substring(6)}.jpg');
  } else if (value.startsWith('file:') && !kIsWeb) {
    final f = File(value.substring(5));
    if (!f.existsSync()) return null;
    img = FileImage(f);
  }
  if (img == null) return null;
  return cacheWidth == null ? img : ResizeImage(img, width: cacheWidth, policy: ResizeImagePolicy.fit);
}

/// Ảnh mặc định cho thẻ đếm ngược chưa chọn ảnh: cố định theo [seed] để không nhảy ảnh mỗi lần mở.
String fallbackCover(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return themeImages[h % themeImages.length].value;
}

/// Chép ảnh người dùng chọn vào thư mục của app (ảnh gốc có thể bị xoá khỏi thư viện). Ảnh không rời máy.
Future<String?> importCoverPhoto(BuildContext context) async {
  XFile? f;
  try {
    f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
  } catch (_) {
    if (context.mounted) showFlowSnack(context, 'Chưa mở được thư viện ảnh. Kiểm tra quyền trong cài đặt máy.');
    return null;
  }
  if (f == null) return null;
  final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'covers'));
  await dir.create(recursive: true);
  final ext = p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path);
  final stored = p.join(dir.path, '${newId()}$ext');
  await File(f.path).copy(stored);
  return 'file:$stored';
}

/// Xoá file ảnh tự chọn khi không dùng nữa (ảnh có sẵn và preset thì bỏ qua).
Future<void> discardCover(String? value) async {
  if (value == null || !value.startsWith('file:')) return;
  try {
    final f = File(value.substring(5));
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// Lưu lựa chọn nền hoặc ảnh thẻ vào Cài đặt [key]; ảnh tự chọn cũ không còn dùng thì xoá khỏi máy.
Future<void> saveCover(WidgetRef ref, String key, String value) async {
  final repo = await ref.read(repoProvider.future);
  final old = (await ref.read(appDataProvider.future)).settings[key];
  await repo.setSetting(key, value);
  if (old != value) await discardCover(old);
  ref.invalidate(appDataProvider);
}

/// Mở bảng chọn ảnh rồi lưu vào [key]. Trả true khi có đổi.
Future<bool> pickAndSaveCover(BuildContext context, WidgetRef ref, String key, {required String title}) async {
  final cur = (await ref.read(appDataProvider.future)).settings[key];
  if (!context.mounted) return false;
  final v = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(title, style: ctx.text.titleLarge)),
          Expanded(
            child: BackgroundGrid(
              current: cur,
              presets: false,
              noneLabel: 'Ảnh mẫu',
              onPick: (v) => Navigator.pop(ctx, v),
              onUpload: () async {
                final v = await importCoverPhoto(ctx);
                if (v != null && ctx.mounted) Navigator.pop(ctx, v);
              },
            ),
          ),
        ]),
      ),
    ),
  );
  if (v == null || v == (cur ?? '')) return false;
  await saveCover(ref, key, v);
  return true;
}

/// Hình nền đang dùng, đặt ở gốc app để mọi màn đọc được (không cần Riverpod).
class WallpaperScope extends InheritedWidget {
  const WallpaperScope({super.key, required this.value, required this.dim, required super.child});
  final String value;
  final String dim;

  static WallpaperScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WallpaperScope>();

  @override
  bool updateShouldNotify(WallpaperScope old) => old.value != value || old.dim != dim;
}

/// Lớp hình nền phủ kín vùng của nó. Ảnh có lớp đệm màu giấy đậm dần xuống dưới để chữ nằm trực tiếp trên nền
/// (tiêu đề mục, chữ phụ) luôn đạt tương phản; dải màu thì không cần.
class WallpaperLayer extends StatelessWidget {
  const WallpaperLayer({super.key, required this.value, this.dim = 'medium', this.cacheWidth});
  final String value;
  final String dim;

  /// Bề rộng giải mã ảnh (px); mặc định theo bề rộng màn hình.
  final int? cacheWidth;

  static (double, double, double) scrim(String dim, bool dark) => switch (dim) {
        'vivid' => dark ? (0.42, 0.64, 0.78) : (0.30, 0.52, 0.70),
        'soft' => dark ? (0.72, 0.84, 0.92) : (0.66, 0.80, 0.88),
        _ => dark ? (0.58, 0.76, 0.86) : (0.50, 0.68, 0.80),
      };

  /// Làm mềm ảnh để hoạ tiết dày (hoa, lá) không đè lên chữ; mức "Rõ" giữ nguyên nét.
  static double blur(String dim) => switch (dim) { 'vivid' => 0, 'soft' => 7, _ => 2.5 };

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final mq = MediaQuery.maybeOf(context);
    final w = cacheWidth ?? (((mq?.size.width ?? 400) * (mq?.devicePixelRatio ?? 2)).round()).clamp(200, 1600);
    final img = coverProvider(value, cacheWidth: w);
    if (img == null) {
      final pr = presetOf(value) ?? wallpaperPresets[1];
      return CustomPaint(painter: _MeshPainter(p.isDark ? pr.dark : pr.light), child: const SizedBox.expand());
    }
    final (a, b, c) = scrim(dim, p.isDark);
    final sigma = blur(dim) * (cacheWidth == null ? 1 : 0.5);
    final photo = Image(
      image: img,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: p.paper),
      if (sigma > 0)
        ClipRect(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.mirror),
            child: photo,
          ),
        )
      else
        photo,
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.3, 1],
            colors: [p.paper.withValues(alpha: a), p.paper.withValues(alpha: b), p.paper.withValues(alpha: c)],
          ),
        ),
      ),
    ]);
  }
}

class _MeshPainter extends CustomPainter {
  _MeshPainter(this.c);
  final List<Color> c;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = c[0]);
    void blob(Offset center, double r, Color color) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }

    final d = size.longestSide;
    blob(Offset(size.width * 0.05, size.height * 0.02), d * 0.55, c[1]);
    blob(Offset(size.width * 1.0, size.height * 0.16), d * 0.45, c[2]);
    blob(Offset(size.width * 0.1, size.height * 0.92), d * 0.5, c[3]);
  }

  @override
  bool shouldRepaint(_MeshPainter old) => !listEquals(old.c, c);
}

/// Đặt hình nền phía sau một màn (mọi route toàn màn hình đi qua đây, xem [WallpaperPageTransitions]).
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = WallpaperScope.maybeOf(context);
    final value = s?.value ?? wallpaperPresets[1].value;
    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            child: WallpaperLayer(key: ValueKey('$value|${s?.dim}'), value: value, dim: s?.dim ?? 'medium'),
          ),
        ),
      ),
      child,
    ]);
  }
}

/// Bọc hiệu ứng chuyển trang mặc định: mỗi màn tự mang hình nền nên lúc chuyển không lộ màn phía dưới.
class WallpaperPageTransitions extends PageTransitionsBuilder {
  const WallpaperPageTransitions(this.inner);
  final PageTransitionsBuilder inner;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => inner.delegatedTransition;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(
          route, context, animation, secondaryAnimation, route.opaque ? AppBackdrop(child: child) : child);
}

/// Lưới chọn nền: dải màu (tuỳ chọn), ảnh của bạn, rồi ảnh có sẵn.
class BackgroundGrid extends StatelessWidget {
  const BackgroundGrid({
    super.key,
    required this.current,
    required this.onPick,
    required this.onUpload,
    this.presets = true,
    this.noneLabel,
    this.shrinkWrap = false,
  });
  final String? current;
  final ValueChanged<String> onPick;
  final VoidCallback onUpload;
  final bool presets;

  /// Ô "bỏ ảnh" (trả giá trị rỗng); null thì không có ô này.
  final String? noneLabel;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final cur = current ?? '';
    final custom = cur.startsWith('file:') ? cur : null;
    Widget tile({required Widget child, required bool selected, required VoidCallback onTap, required String label}) =>
        Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.all(selected ? 3 : 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: selected ? p.base(Tone.klass) : Colors.transparent, width: 2.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(selected ? 13 : 16),
                child: Stack(fit: StackFit.expand, children: [
                  child,
                  if (selected)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(color: p.base(Tone.klass), shape: BoxShape.circle),
                        child: Icon(LucideIcons.check, size: 14, color: p.onAccent),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
    Widget caption(String text, {Color? color}) => Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 6, 7),
            child: Text(text,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: color ?? Colors.white,
                    shadows: color == null ? const [Shadow(color: Color(0x99000000), blurRadius: 6)] : null)),
          ),
        );
    return GridView(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.72),
      children: [
        if (noneLabel != null)
          tile(
            label: noneLabel!,
            selected: cur.isEmpty,
            onTap: () => onPick(''),
            child: Container(
              color: p.surface2,
              alignment: Alignment.center,
              child: Text(noneLabel!, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink2)),
            ),
          ),
        if (presets)
          for (final h in wallpaperPresets)
            tile(
              label: h.name,
              selected: cur == h.value,
              onTap: () => onPick(h.value),
              child: Stack(fit: StackFit.expand, children: [
                WallpaperLayer(value: h.value),
                caption(h.name, color: p.ink),
              ]),
            ),
        tile(
          label: 'Chọn ảnh trong máy',
          selected: custom != null,
          onTap: onUpload,
          child: custom != null && coverProvider(custom) != null
              ? Stack(fit: StackFit.expand, children: [
                  Image(image: coverProvider(custom, cacheWidth: 300)!, fit: BoxFit.cover),
                  caption('Đổi ảnh khác'),
                ])
              : Container(
                  color: p.surface,
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: p.soft(Tone.klass), shape: BoxShape.circle),
                      child: Icon(LucideIcons.imageUp, size: 20, color: p.strong(Tone.klass)),
                    ),
                    const SizedBox(height: 8),
                    Text('Ảnh của bạn', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.ink2)),
                  ]),
                ),
        ),
        for (final t in themeImages)
          tile(
            label: t.name,
            selected: cur == t.value,
            onTap: () => onPick(t.value),
            child: Stack(fit: StackFit.expand, children: [
              Image(
                  image: ResizeImage(AssetImage(t.asset), width: 300, policy: ResizeImagePolicy.fit),
                  fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.55, 1],
                    colors: [Color(0x00000000), Color(0x66000000)],
                  ),
                ),
              ),
              caption(t.name),
            ]),
          ),
      ],
    );
  }
}
