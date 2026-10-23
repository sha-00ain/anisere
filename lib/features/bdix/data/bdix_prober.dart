import 'dart:io';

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

    final http.Response response;
    try {
      response = await client.get(server.baseUri).timeout(httpTimeout);
    } catch (_) {
      return BdixProbeResult(
        serverId: server.id,
        reachable: false,
        checkedAt: now,
        latencyMs: best.inMilliseconds,
        error: 'Web server did not answer',
      );
    }
    final int status = response.statusCode;
    final bool ok = status >= 200 && status < 400;
    return BdixProbeResult(
      serverId: server.id,
      reachable: ok,
      checkedAt: now,
      latencyMs: best.inMilliseconds,
      httpStatus: status,
      error: ok ? null : 'HTTP $status',
    );
  }

  Future<List<BdixProbeResult>> probeAll(List<BdixServer> servers, {int concurrency = 8}) {
    return runPooled<BdixServer, BdixProbeResult>(servers, concurrency, probe);
  }
}
