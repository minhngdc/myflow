import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_lock.dart';
import 'core/theme.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/lock_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'features/widgets/ui.dart';
import 'state/providers.dart';

class MyFlowApp extends ConsumerWidget {
  const MyFlowApp({super.key, this.showSplash = true});

  /// Tắt trong test để vào thẳng nội dung.
  final bool showSplash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = switch (ref.watch(appDataProvider).value?.settings['theme']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return MaterialApp(
      title: 'MyFlow',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      home: AppGate(showSplash: showSplash),
    );
  }
}

/// Thứ tự vào app: Splash → tạo hồ sơ (lần đầu) → khoá PIN (nếu bật) → onboarding → khung chính.
class AppGate extends ConsumerStatefulWidget {
  const AppGate({super.key, this.showSplash = true});
  final bool showSplash;

  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> with WidgetsBindingObserver {
  late bool _splashDone = !widget.showSplash;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      if (at != null && DateTime.now().difference(at) >= AppLock.relockAfter) {
        ref.read(appUnlockedProvider.notifier).set(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    final data = async.value;
    final unlocked = ref.watch(appUnlockedProvider);
    Widget child;
    if (!_splashDone || (data == null && !async.hasError)) {
      child = SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splashDone = true));
    } else if (data == null) {
      child = Scaffold(key: const ValueKey('error'), body: ErrorView(async.error!));
    } else if (data.settings['auth_done'] != '1') {
      child = AuthScreen(key: const ValueKey('auth'), data: data);
    } else if (AppLock.enabled(data.settings) && !unlocked) {
      child = LockScreen(
          key: const ValueKey('lock'), data: data, onUnlocked: () => ref.read(appUnlockedProvider.notifier).set(true));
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
