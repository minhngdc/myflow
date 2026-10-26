import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../data/app_data.dart';
import '../../state/providers.dart';
import '../widgets/mascot.dart';
import '../widgets/ui.dart';
import '../widgets/wallpaper.dart';
import 'companion_screen.dart';
import 'settings_screen.dart';

/// Giao diện toàn app (V15 mục 7.1, A15): sáng/tối/theo máy, hình nền phủ mọi màn (appbar, các tab, màn con, cài
/// đặt), độ rõ của ảnh và bảng màu bề mặt. Thẻ nội dung luôn giữ bề mặt đặc; màu mang nghĩa không đổi. Nền nhà của
/// nhân vật là cài đặt riêng. Lựa chọn lưu trên máy, ảnh của bạn không tải lên mạng.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  Future<void> _set(WidgetRef ref, String key, String value) async {
    HapticFeedback.selectionClick();
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(key, value);
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appDataProvider).value;
    if (data == null) return const Scaffold(body: LoadingView());
    final wp = data.wallpaper;
    final photo = coverProvider(wp) != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Giao diện toàn app')),
      body: ListView(padding: const EdgeInsets.fromLTRB(0, 0, 0, 40), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FadeSlideIn(child: _Preview(data: data)),
            const SectionHeader('Chế độ màu'),
            FlowSegmented<String>(
              values: const ['system', 'light', 'dark'],
              labels: const ['Theo máy', 'Sáng', 'Tối'],
              selected: data.settings['theme'] ?? 'system',
              onChanged: (v) => _set(ref, 'theme', v),
            ),
            SectionHeader('Hình nền · ${wallpaperName(wp)}'),
          ]),
        ),
        BackgroundGrid(
          current: wp,
          shrinkWrap: true,
          onPick: (v) {
            HapticFeedback.selectionClick();
            saveCover(ref, 'wallpaper', v);
          },
          onUpload: () async {
            final v = await importCoverPhoto(context);
            if (v != null) await saveCover(ref, 'wallpaper', v);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: photo
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const SectionHeader('Độ rõ của ảnh nền', first: true),
                      FlowSegmented<String>(
                        values: wallpaperDims.keys.toList(),
                        labels: wallpaperDims.values.toList(),
                        selected: data.wallpaperDim,
                        onChanged: (v) => _set(ref, 'wallpaper_dim', v),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
                        child: Muted('Ảnh càng rõ thì lớp đệm càng mỏng. Chữ trên thẻ luôn giữ nền đặc để dễ đọc.',
                            size: 12.5),
                      ),
                    ])
                  : const SizedBox(width: double.infinity),
            ),
            const NoteBox(
              icon: LucideIcons.shieldCheck,
              child: Text('Ảnh bạn chọn được chép vào app, không tải lên mạng. Ảnh sáng hay nhiều hoạ tiết vẫn có lớp '
                  'đệm để chữ đọc rõ.'),
            ),
            const SectionHeader('Bảng màu bề mặt'),
            PaletteGrid(selected: data.settings['palette'] ?? 'giay', onPick: (v) => _set(ref, 'palette', v)),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Muted(
                  'Chỉ đổi nền thẻ và bề mặt; màu mang nghĩa (sự kiện, xung đột, nhóm, hạn, gợi ý) giữ nguyên ở mọi bảng.',
                  size: 12.5),
            ),
            const SizedBox(height: 16),
            FlowCard(
              onTap: () => pushScreen(context, const CompanionScreen()),
              child: Row(children: [
                const KitIcon('favorite', size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Bạn đồng hành và Nền nhà',
                        style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const Muted('Nền nhà chỉ đổi căn phòng sau nhân vật, không đổi hình nền app.', size: 12.5),
                  ]),
                ),
                Icon(LucideIcons.chevronRight, size: 18, color: context.flow.ink3),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Điện thoại thu nhỏ: hình nền phủ cả appbar và nền, thẻ vẫn đặc, thanh dưới nổi. Xem trước đúng điều sẽ thấy.
class _Preview extends StatelessWidget {
  const _Preview({required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    Widget line(double w, {double h = 7, Color? c}) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: c ?? p.surface3, borderRadius: BorderRadius.circular(4)),
        );
    Widget card(Tone tone, double w) => Container(
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: p.cardShadow,
          ),
          child: Row(children: [
            Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: p.soft(tone), borderRadius: BorderRadius.circular(7))),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                line(w, c: p.ink.withValues(alpha: 0.75)),
                const SizedBox(height: 4),
                line(w * 0.6),
              ]),
            ),
          ]),
        );
    return Center(
      child: Container(
        width: 210,
        height: 300,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: p.isDark ? const Color(0xFF05080D) : const Color(0xFF1C2433),
          borderRadius: BorderRadius.circular(30),
          boxShadow: p.liftShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: Stack(fit: StackFit.expand, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              child: WallpaperLayer(
                  key: ValueKey('${data.wallpaper}|${data.wallpaperDim}'),
                  value: data.wallpaper,
                  dim: data.wallpaperDim,
                  cacheWidth: 420),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(LucideIcons.menu, size: 13, color: p.ink),
                  const SizedBox(width: 8),
                  Text('Hôm nay', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.ink)),
                  const Spacer(),
                  const ProfileAvatar(size: 20, ring: false),
                ]),
                const SizedBox(height: 12),
                Text('CHÀO BUỔI SÁNG',
                    style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: p.ink2)),
                const SizedBox(height: 8),
                card(Tone.klass, 90),
                card(Tone.group, 70),
                card(Tone.deadline, 80),
              ]),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 10,
              child: Container(
                height: 30,
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: p.cardShadow,
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  for (final i in [LucideIcons.sun, LucideIcons.calendarDays, LucideIcons.plus, LucideIcons.listChecks])
                    Icon(i, size: 13, color: i == LucideIcons.sun ? p.strong(Tone.klass) : p.ink3),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
