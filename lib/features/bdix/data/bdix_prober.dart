import 'dart:io';

import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/core/utils/task_pool.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:http/http.dart' as http;

/// Opens a TCP connection and returns how long it took, or null when it failed.
typedef TcpConnect = Future<Duration?> Function(String host, int port, Duration timeout);

Future<Duration?> defaultTcpConnect(String host, int port, Duration timeout) async {
  final Stopwatch watch = Stopwatch()..start();
  try {
    final Socket socket = await Socket.connect(host, port, timeout: timeout);
    watch.stop();
    socket.destroy();
    return watch.elapsed;
  } catch (_) {
    return null;
  }
}

/// Measures how fast each BDIX server answers (TCP connect time, like a ping)
/// and checks that it really serves web pages.
class BdixProber {
  BdixProber({
    required this.client,
    TcpConnect? connect,
    this.connectTimeout = const Duration(seconds: 2),
    this.httpTimeout = const Duration(seconds: 4),
  }) : connect = connect ?? defaultTcpConnect;

  final http.Client client;
  final TcpConnect connect;
  final Duration connectTimeout;
  final Duration httpTimeout;

  Future<BdixProbeResult> probe(BdixServer server) async {
    final DateTime now = DateTime.now();
    final Duration? first = await connect(server.host, server.port, connectTimeout);
    if (first == null) {
      return BdixProbeResult(
        serverId: server.id,
        reachable: false,
        checkedAt: now,
        error: 'No connection',
      );
    }
    final Duration? second = await connect(server.host, server.port, connectTimeout);
    final Duration best = (second != null && second < first) ? second : first;

    final List<Uri> candidates = <Uri>[
      server.baseUri,
      for (final String path in server.paths) server.baseUri.resolve(path),
    ];
    final Set<String> tried = <String>{};
    int? lastStatus;
    for (final Uri candidate in candidates) {
      if (!tried.add(candidate.toString())) continue;
      try {
        final http.Response response = await client
            .get(candidate, headers: browserHeadersFor(candidate))
            .timeout(httpTimeout);
        lastStatus = response.statusCode;
        final int status = response.statusCode;
        // 401/403 still prove that the web server is alive; the app should attempt the configured
        // media path or authenticated API instead of incorrectly discarding the whole server.
        final bool ok = (status >= 200 && status < 400) || status == 401 || status == 403;
        if (ok) {
          return BdixProbeResult(
            serverId: server.id,
            reachable: true,
            checkedAt: now,
            latencyMs: best.inMilliseconds,
            httpStatus: status,
          );
        }
      } catch (_) {
        // Try the configured media paths too; some servers disable their root page.
      }
    }
    return BdixProbeResult(
      serverId: server.id,
      reachable: false,
      checkedAt: now,
      latencyMs: best.inMilliseconds,
      httpStatus: lastStatus,
      error: lastStatus == null ? 'Web server did not answer' : 'HTTP $lastStatus',
    );
  }

  Future<List<BdixProbeResult>> probeAll(List<BdixServer> servers, {int concurrency = 8}) {
    return runPooled<BdixServer, BdixProbeResult>(servers, concurrency, probe);
  }
}
