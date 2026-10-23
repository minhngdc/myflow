import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'features/widgets/mascot.dart';
import 'features/widgets/ui.dart';
import 'state/providers.dart';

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
        theme: buildTheme(Brightness.light, palette: palette, dynamicScheme: lightDynamic),
        darkTheme: buildTheme(Brightness.dark, palette: palette, dynamicScheme: darkDynamic),
        themeMode: mode,
        builder: (context, child) => MascotScope(enabled: settings?['mascot'] != '0', child: child!),
        home: AppGate(showSplash: showSplash),
      ),
    );
  }
}

/// Thứ tự vào app: Splash → Onboarding (lần đầu, 2 trang) → khung chính. Không có tài khoản, không có hồ sơ.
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
    final data = async.value;
    Widget child;
    if (!_splashDone || (data == null && !async.hasError)) {
      child = SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splashDone = true));
    } else if (data == null) {
      child = Scaffold(key: const ValueKey('error'), body: ErrorView(async.error!));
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
