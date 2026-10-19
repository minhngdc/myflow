import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'state/providers.dart';

class MyFlowApp extends ConsumerStatefulWidget {
  const MyFlowApp({super.key});

  @override
  ConsumerState<MyFlowApp> createState() => _MyFlowAppState();
}

class _MyFlowAppState extends ConsumerState<MyFlowApp> {
  bool _splash = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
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
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _splash ? const SplashScreen(key: ValueKey('splash')) : const HomeShell(key: ValueKey('shell')),
      ),
    );
  }
}
