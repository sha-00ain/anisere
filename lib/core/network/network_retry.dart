import 'dart:async';
import 'dart:math' as math;

/// Executes [action] with exponential backoff and jitter.
/// Retries if [shouldRetry] returns true (defaults to retrying on exceptions).
Future<T> retryWithBackoff<T>(
  Future<T> Function() action, {
  int maxRetries = 3,
  Duration initialDelay = const Duration(milliseconds: 300),
  double factor = 2.0,
  double jitter = 0.25,
  bool Function(Object error)? shouldRetry,
}) async {
  int attempt = 0;
  Duration delay = initialDelay;
  final math.Random random = math.Random();

  while (true) {
    try {
      return await action();
    } catch (error) {
      attempt++;
      if (attempt >= maxRetries || (shouldRetry != null && !shouldRetry(error))) {
        rethrow;
      }
      final double jitterMultiplier = 1.0 + (random.nextDouble() * 2 - 1) * jitter;
      final int ms = (delay.inMilliseconds * jitterMultiplier).round();
      await Future<void>.delayed(Duration(milliseconds: ms > 0 ? ms : 10));
      delay = Duration(milliseconds: (delay.inMilliseconds * factor).round());
    }
  }
}
