import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';

class MyFlowApp extends StatefulWidget {
  const MyFlowApp({super.key});

  @override
  State<MyFlowApp> createState() => _MyFlowAppState();
}

class _MyFlowAppState extends State<MyFlowApp> {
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
    return MaterialApp(
      title: 'MyFlow',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _splash
            ? const SplashScreen(key: ValueKey('splash'))
            : const HomeShell(key: ValueKey('shell')),
      ),
    );
  }
}
