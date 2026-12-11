import 'dart:io';

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// In-memory diagnostics logger, keeping timestamped lines for display in Settings
/// and export/reporting.
class AppLog {
  const AppLog._();

  static const int maxLines = 200;
  static final List<String> _lines = <String>[];
  static final List<void Function(String)> _listeners = <void Function(String)>[];

  static File? _file;

  /// What the PREVIOUS run logged. A run that ended in a crash leaves its last lines here, so
  /// "Copy log" in Settings shows what happened just before.
  static String previousSession = '';

  /// Starts keeping the log in a file too (written line by line, so a crash does not lose it).
  static void enablePersistence() {
    try {
      final File file = File('${Directory.systemTemp.path}${Platform.pathSeparator}anisere_session.log');
      if (file.existsSync()) {
        final String old = file.readAsStringSync();
        previousSession = old.length > 8000 ? old.substring(old.length - 8000) : old;
      }
      file.writeAsStringSync('');
      _file = file;
    } catch (_) {
      _file = null;
    }
  }

  /// The previous run's lines followed by this run's lines.
  static String get fullText => previousSession.isEmpty
      ? text
      : '--- previous run ---\n$previousSession\n--- this run ---\n$text';

  static void addListener(void Function(String) listener) {
    _listeners.add(listener);
  }

  static void removeListener(void Function(String) listener) {
    _listeners.remove(listener);
  }

  static void add(String message) {
    final String line = '${DateTime.now().toIso8601String()} $message';
    _lines.add(line);
    try {
      _file?.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {}
    if (_lines.length > maxLines) {
      _lines.removeAt(0);
    }
    for (final void Function(String) listener in _listeners) {
      try {
        listener(line);
      } catch (_) {}
    }
  }

  static void debug(String message, [String? tag]) {
    final String prefix = tag != null ? '[$tag] ' : '';
    add('[DEBUG] $prefix$message');
  }

  static void info(String message, [String? tag]) {
    final String prefix = tag != null ? '[$tag] ' : '';
    add('[INFO] $prefix$message');
  }

  static void warning(String message, [String? tag]) {
    final String prefix = tag != null ? '[$tag] ' : '';
    add('[WARN] $prefix$message');
  }

  static void error(String message, [Object? error, StackTrace? stack, String? tag]) {
    final String prefix = tag != null ? '[$tag] ' : '';
    final StringBuffer buffer = StringBuffer('[ERROR] $prefix$message');
    if (error != null) {
      buffer.write(' - Details: $error');
    }
    if (stack != null) {
      buffer.write('\n$stack');
    }
    add(buffer.toString());
  }

  static List<String> get lines => List<String>.unmodifiable(_lines);

  static String get text => _lines.join('\n');

  static void clear() {
    _lines.clear();
  }

  /// Records Flutter errors and uncaught errors, and still reports them as usual.
  static void install() {
    enablePersistence();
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
