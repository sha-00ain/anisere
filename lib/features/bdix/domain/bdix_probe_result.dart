class BdixProbeResult {
  const BdixProbeResult({
    required this.serverId,
    required this.reachable,
    required this.checkedAt,
    this.latencyMs,
    this.httpStatus,
    this.error,
    this.consecutiveFailures = 0,
    this.lastSeenOnline,
  });

  final String serverId;

  /// True when the server accepted a connection and answered an HTTP request.
  final bool reachable;
  final DateTime checkedAt;

  /// TCP connect time in milliseconds (best of two tries).
  final int? latencyMs;
  final int? httpStatus;
  final String? error;

  /// Number of consecutive probe failures.
  final int consecutiveFailures;

  /// When the server was last confirmed reachable.
  final DateTime? lastSeenOnline;

  /// Computed reliability and speed score (0 to 100).
  int get score {
    if (!reachable) return 0;
    int base = 100;
    final int latency = latencyMs ?? 200;
    if (latency > 150) {
      base -= 40;
    } else if (latency > 70) {
      base -= 20;
    } else if (latency > 30) {
      base -= 10;
    }
    base -= (consecutiveFailures * 15);
    return base.clamp(1, 100);
  }
}
