import 'package:anisere/core/memory/memory_pressure_handler.dart';
import 'package:anisere/core/theme/app_scroll_behavior.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/shell/main_shell.dart';
import 'package:flutter/material.dart';

class AniSereApp extends StatelessWidget {
  const AniSereApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MemoryPressureHandler(
      child: MaterialApp(
        title: 'AniSere',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        scrollBehavior: const AppScrollBehavior(),
        home: const MainShell(),
      ),
    );
  }
}
