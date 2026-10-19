import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'features/shell/home_shell.dart';
import 'state/providers.dart';

class MyFlowApp extends ConsumerWidget {
  const MyFlowApp({super.key});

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
      home: const HomeShell(),
    );
  }
}
