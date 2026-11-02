import 'package:anisere/app.dart';
import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppLog.install();
  // Keep decoded images small: at most 150 images and 80 MB.
  PaintingBinding.instance.imageCache
    ..maximumSize = 150
    ..maximumSizeBytes = 80 * 1024 * 1024;
  // Loads the native libmpv bindings used by the video player.
  MediaKit.ensureInitialized();
  runApp(
    ProviderScope(
      // Riverpod 3 retries failed providers by default. Show the error immediately instead.
      retry: (int retryCount, Object error) => null,
      child: const AniSereApp(),
    ),
  );
}
