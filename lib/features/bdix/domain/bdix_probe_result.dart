class BdixProbeResult {
  const BdixProbeResult({
    required this.serverId,
    required this.reachable,
    required this.checkedAt,
    this.latencyMs,
    this.httpStatus,
    this.error,
  });

  final String serverId;

  /// True when the server accepted a connection and answered an HTTP request.
  final bool reachable;
  final DateTime checkedAt;

  /// TCP connect time in milliseconds (best of two tries).
  final int? latencyMs;
  final int? httpStatus;
  final String? error;
}
