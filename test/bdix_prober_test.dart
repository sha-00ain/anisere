import 'package:anisere/features/bdix/data/bdix_prober.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const BdixServer server = BdixServer(name: 'A', baseUrl: 'http://10.0.0.5/');

  test('a server that refuses the connection is unreachable and no web request is made', () async {
    int webRequests = 0;
    final MockClient client = MockClient((http.Request request) async {
      webRequests++;
      return http.Response('ok', 200);
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async => null,
    );

    final BdixProbeResult result = await prober.probe(server);

    expect(result.reachable, isFalse);
    expect(result.error, 'No connection');
    expect(result.latencyMs, isNull);
    expect(webRequests, 0);
  });

  test('latency is the best of two connects', () async {
    int calls = 0;
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('ok', 200);
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async {
        calls++;
        return Duration(milliseconds: calls == 1 ? 20 : 10);
      },
    );

    final BdixProbeResult result = await prober.probe(server);

    expect(result.reachable, isTrue);
    expect(result.latencyMs, 10);
    expect(result.httpStatus, 200);
    expect(result.error, isNull);
    expect(result.serverId, server.id);
  });

  test('an HTTP error status makes the server unusable but keeps the latency', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('boom', 500);
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 7),
    );

    final BdixProbeResult result = await prober.probe(server);

    expect(result.reachable, isFalse);
    expect(result.httpStatus, 500);
    expect(result.error, 'HTTP 500');
    expect(result.latencyMs, 7);
  });

  test('a web server that does not answer is reported', () async {
    final MockClient client = MockClient((http.Request request) async {
      throw http.ClientException('connection reset');
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 4),
    );

    final BdixProbeResult result = await prober.probe(server);

    expect(result.reachable, isFalse);
    expect(result.error, 'Web server did not answer');
    expect(result.latencyMs, 4);
  });


  test('a protected server is reachable and configured media paths are probed', () async {
    final List<Uri> requested = <Uri>[];
    final MockClient client = MockClient((http.Request request) async {
      requested.add(request.url);
      return http.Response('forbidden', request.url.path == '/Movies/' ? 403 : 404);
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 5),
    );
    const BdixServer withPath = BdixServer(
      name: 'protected', baseUrl: 'http://10.0.0.5/', paths: <String>['/Movies/'],
    );
    final BdixProbeResult result = await prober.probe(withPath);
    expect(requested, <Uri>[Uri.parse('http://10.0.0.5/'), Uri.parse('http://10.0.0.5/Movies/')]);
    expect(result.reachable, isTrue);
    expect(result.httpStatus, 403);
  });

  test('probeAll keeps the input order', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('ok', 200);
    });
    final BdixProber prober = BdixProber(
      client: client,
      connect: (String host, int port, Duration timeout) async {
        return host == '10.0.0.2' ? null : const Duration(milliseconds: 5);
      },
    );
    const List<BdixServer> servers = <BdixServer>[
      BdixServer(name: 'one', baseUrl: 'http://10.0.0.1/'),
      BdixServer(name: 'two', baseUrl: 'http://10.0.0.2/'),
      BdixServer(name: 'three', baseUrl: 'http://10.0.0.3/'),
    ];

    final List<BdixProbeResult> results = await prober.probeAll(servers, concurrency: 2);

    expect(results.map((BdixProbeResult r) => r.serverId), servers.map((BdixServer s) => s.id));
    expect(results.map((BdixProbeResult r) => r.reachable), <bool>[true, false, true]);
  });
}
