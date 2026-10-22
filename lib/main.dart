import 'package:anisere/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  runApp(
    ProviderScope(
      // Riverpod 3 retries failed providers by default. Show the error immediately instead.
      retry: (int retryCount, Object error) => null,
      child: const AniSereApp(),
    ),
  );
}
