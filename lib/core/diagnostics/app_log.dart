import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';

/// The last few errors of the app, kept in memory so they can be copied from Settings.
class AppLog {
  const AppLog._();

  static const int maxLines = 200;
  static final List<String> _lines = <String>[];

  static void add(String message) {
    _lines.add('${DateTime.now().toIso8601String()} $message');
    if (_lines.length > maxLines) {
      _lines.removeAt(0);
    }
  }

  static List<String> get lines => List<String>.unmodifiable(_lines);

  static String get text => _lines.join('\n');

  static void clear() => _lines.clear();

  /// Records Flutter errors and uncaught errors, and still reports them as usual.
  static void install() {
    final FlutterExceptionHandler? previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      add('FlutterError: ${details.exceptionAsString()}');
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      add('Uncaught: $error\n$stack');
      return false;
    };
  }
}
