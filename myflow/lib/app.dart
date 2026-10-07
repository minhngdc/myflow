import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'features/shell/home_shell.dart';

class MyFlowApp extends StatelessWidget {
  const MyFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyFlow',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const HomeShell(),
    );
  }
}
