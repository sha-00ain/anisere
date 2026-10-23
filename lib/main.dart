import 'package:anisere/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
