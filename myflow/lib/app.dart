import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/kit.dart';
import 'core/theme.dart';
import 'features/auth/auth_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'features/widgets/mascot.dart';
import 'features/widgets/ui.dart';
import 'features/widgets/wallpaper.dart';
import 'state/account.dart';
import 'state/providers.dart';

/// Hiệu ứng chuyển trang theo nền tảng, bọc thêm hình nền toàn app cho từng màn.
const _transitions = PageTransitionsTheme(builders: {
  TargetPlatform.android: WallpaperPageTransitions(PredictiveBackPageTransitionsBuilder()),
  TargetPlatform.iOS: WallpaperPageTransitions(CupertinoPageTransitionsBuilder()),
  TargetPlatform.macOS: WallpaperPageTransitions(CupertinoPageTransitionsBuilder()),
  TargetPlatform.windows: WallpaperPageTransitions(FadeForwardsPageTransitionsBuilder()),
  TargetPlatform.linux: WallpaperPageTransitions(FadeForwardsPageTransitionsBuilder()),
  TargetPlatform.fuchsia: WallpaperPageTransitions(FadeForwardsPageTransitionsBuilder()),
});

class MyFlowApp extends ConsumerWidget {
  const MyFlowApp({super.key, this.showSplash = true});

  /// Tắt trong test để vào thẳng nội dung.
  final bool showSplash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appDataProvider).value?.settings;
    final mode = switch (settings?['theme']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final palette = settings?['palette'];
    // "Theo hình nền máy" (Material You, Android 12+): chỉ lấy tông nền trung tính, màu mang nghĩa giữ nguyên.
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => MaterialApp(
        title: 'MyFlow',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, palette: palette, dynamicScheme: lightDynamic)
            .copyWith(pageTransitionsTheme: _transitions),
        darkTheme: buildTheme(Brightness.dark, palette: palette, dynamicScheme: darkDynamic)
            .copyWith(pageTransitionsTheme: _transitions),
        themeMode: mode,
        builder: (context, child) {
          final species = Kit.normSpecies(settings?['avatar_species']);
          final avatar = settings?['profile_avatar'];
          return WallpaperScope(
            // Hình nền toàn app (V15 mục 7.1); bản cũ chỉ có nền hero lưu ở 'hero_bg'.
            value: settings?['wallpaper'] ?? settings?['hero_bg'] ?? 'preset:sky',
            dim: settings?['wallpaper_dim'] ?? 'medium',
            child: MascotScope(
              enabled: settings?['mascot'] != '0',
              species: species,
              avatar: Kit.avatars.contains(avatar) ? avatar! : Kit.defaultAvatar(species),
              // Giờ kiểu Việt Nam (24 giờ) cho mọi bộ chọn giờ.
              child: MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
            ),
          );
        },
        home: AppGate(showSplash: showSplash),
      ),
    );
  }
}

/// Thứ tự vào app: Splash → Đăng nhập/Đăng ký (lần đầu hoặc sau khi đăng xuất; có lối dùng không cần tài khoản)
/// → Onboarding (lần đầu) → khung chính.
class AppGate extends ConsumerStatefulWidget {
  const AppGate({super.key, this.showSplash = true});
  final bool showSplash;

  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> {
  late bool _splashDone = !widget.showSplash;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final auth = ref.watch(authProvider);
    final data = async.value;
    Widget child;
    if (!_splashDone || (data == null && !async.hasError) || auth.status == AuthStatus.unknown) {
      child = SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splashDone = true));
    } else if (data == null) {
      child = Scaffold(key: const ValueKey('error'), body: ErrorView(async.error!));
    } else if (!auth.signedIn && (data.settings['auth_choice'] ?? '').isEmpty) {
      child = const AuthScreen(key: ValueKey('auth'));
    } else if (!data.onboarded) {
      child = const OnboardingScreen(key: ValueKey('onboarding'));
    } else {
      child = const HomeShell(key: ValueKey('shell'));
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween<double>(begin: 0.98, end: 1).animate(a), child: c),
      ),
      child: child,
    );
  }
}
