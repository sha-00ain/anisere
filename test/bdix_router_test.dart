import 'helpers/fake_jellyfin.dart';
import 'package:anisere/features/bdix/data/media_server_searcher.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:anisere/features/bdix/data/bdix_router.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_site.dart';

BdixProbeResult _health(BdixServer server, {required bool reachable, int? latencyMs}) {
  return BdixProbeResult(
    serverId: server.id,
    reachable: reachable,
    checkedAt: DateTime(2026),
    latencyMs: latencyMs,
  );
}

Map<String, String> _pagesFor(String host) {
  return <String, String>{
    '$host/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
    '$host/Movies/The Matrix (1999)/':
        directoryIndex('/Movies/The Matrix (1999)/', <String>['matrix.mkv']),
  };
}

void main() {
  const BdixServer slow = BdixServer(
    name: 'Slow',
    baseUrl: 'http://10.0.0.1/',
    paths: <String>['/Movies/'],
  );
  const BdixServer down = BdixServer(
    name: 'Down',
    baseUrl: 'http://10.0.0.2/',
    paths: <String>['/Movies/'],
  );
  const BdixServer fast = BdixServer(
    name: 'Fast',
    baseUrl: 'http://10.0.0.3/',
    paths: <String>['/Movies/'],
  );

  BdixRouter router() {
    final Map<String, String> pages = <String, String>{
      ..._pagesFor('10.0.0.1'),
      ..._pagesFor('10.0.0.2'),
      ..._pagesFor('10.0.0.3'),
    };
    return BdixRouter(searcher: BdixSearcher(client: fakeSite(pages)));
  }

  test('searches only reachable servers and lists the fastest server first', () async {
    final BdixRouteResult result = await router().route(
      servers: <BdixServer>[slow, down, fast],
      health: <String, BdixProbeResult>{
        slow.id: _health(slow, reachable: true, latencyMs: 30),
        down.id: _health(down, reachable: false),
        fast.id: _health(fast, reachable: true, latencyMs: 10),
      },
      titles: <String>['The Matrix'],
      year: 1999,
    );

    expect(result.useFallback, isFalse);
    expect(result.fallbackReason, isNull);
    expect(result.checkedServers, 3);
    expect(result.reachableServers, 2);
    expect(result.matches.length, 2);
    expect(result.matches.first.server.name, 'Fast');
    expect(result.matches.last.server.name, 'Slow');
  });

  test('falls back when no server is set up or all are disabled', () async {
    final BdixRouteResult none = await router().route(
      servers: <BdixServer>[],
      health: <String, BdixProbeResult>{},
      titles: <String>['The Matrix'],
    );
    final BdixRouteResult disabled = await router().route(
      servers: <BdixServer>[slow.copyWith(enabled: false)],
      health: <String, BdixProbeResult>{},
      titles: <String>['The Matrix'],
    );

    expect(none.useFallback, isTrue);
    expect(none.fallbackReason, BdixFallbackReason.noServers);
    expect(disabled.fallbackReason, BdixFallbackReason.noServers);
  });

  test('falls back when every server is unreachable', () async {
    final BdixRouteResult result = await router().route(
      servers: <BdixServer>[down],
      health: <String, BdixProbeResult>{down.id: _health(down, reachable: false)},
      titles: <String>['The Matrix'],
    );

    expect(result.useFallback, isTrue);
    expect(result.fallbackReason, BdixFallbackReason.unreachable);
    expect(result.checkedServers, 1);
    expect(result.reachableServers, 0);
  });

  test('falls back when the title is not on any reachable server', () async {
    final BdixRouteResult result = await router().route(
      servers: <BdixServer>[fast],
      health: <String, BdixProbeResult>{fast.id: _health(fast, reachable: true, latencyMs: 5)},
      titles: <String>['Frozen'],
    );

    expect(result.useFallback, isTrue);
    expect(result.fallbackReason, BdixFallbackReason.noMatch);
    expect(result.reachableServers, 1);
  });

  test('compareMatches orders by score, then latency, then natural file order', () {
    const BdixServer server = BdixServer(name: 'S', baseUrl: 'http://10.0.0.1/');
    final List<BdixMatch> matches = <BdixMatch>[
      const BdixMatch(server: server, label: 'a/ep10.mkv', url: 'u3', score: 1.0, latencyMs: 5),
      const BdixMatch(server: server, label: 'a/ep2.mkv', url: 'u2', score: 1.0, latencyMs: 5),
      const BdixMatch(server: server, label: 'b/ep1.mkv', url: 'u4', score: 1.0, latencyMs: 50),
      const BdixMatch(server: server, label: 'c/ep1.mkv', url: 'u5', score: 0.8, latencyMs: 1),
    ]..sort(compareMatches);

    expect(
      matches.map((BdixMatch m) => m.url),
      <String>['u2', 'u3', 'u4', 'u5'],
    );
  });

  test('with a deadline the answers of fast servers are used and slow servers are not waited for', () async {
    final Map<String, String> pages = <String, String>{
      ..._pagesFor('10.0.0.1'),
      ..._pagesFor('10.0.0.3'),
    };
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.host == '10.0.0.1') {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
      final String key = '${request.url.host}${Uri.decodeComponent(request.url.path)}';
      final String? html = pages[key];
      return html == null ? http.Response('not found', 404) : http.Response(html, 200);
    });
    final BdixRouter slowAware = BdixRouter(searcher: BdixSearcher(client: client));
    final Stopwatch watch = Stopwatch()..start();

    final BdixRouteResult result = await slowAware.route(
      servers: <BdixServer>[slow, fast],
      health: <String, BdixProbeResult>{
        slow.id: _health(slow, reachable: true, latencyMs: 30),
        fast.id: _health(fast, reachable: true, latencyMs: 10),
      },
      titles: <String>['The Matrix'],
      year: 1999,
      deadline: const Duration(milliseconds: 100),
    );

    expect(result.useFallback, isFalse);
    expect(result.matches.map((BdixMatch m) => m.server.name), <String>['Fast']);
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
  });

  test('file listing servers and Jellyfin/Emby servers are searched with their own method', () async {
    const BdixServer media = BdixServer(
      name: 'Media',
      baseUrl: 'http://10.0.0.7:8096/',
      kind: BdixKind.mediaServer,
    );
    final BdixRouter both = BdixRouter(
      searcher: BdixSearcher(client: fakeSite(_pagesFor('10.0.0.3'))),
      mediaSearcher: MediaServerSearcher(client: fakeJellyfin()),
    );

    final BdixRouteResult result = await both.route(
      servers: <BdixServer>[fast, media],
      health: <String, BdixProbeResult>{
        fast.id: _health(fast, reachable: true, latencyMs: 10),
        media.id: _health(media, reachable: true, latencyMs: 20),
      },
      titles: <String>['The Matrix'],
      year: 1999,
    );

    expect(
      result.matches.map((BdixMatch m) => m.server.name).toSet(),
      <String>{'Fast', 'Media'},
    );
    expect(result.matches.first.server.name, 'Fast');
  });

  test('a Jellyfin/Emby server is skipped when there is no media searcher', () async {
    const BdixServer media = BdixServer(
      name: 'Media',
      baseUrl: 'http://10.0.0.7:8096/',
      kind: BdixKind.mediaServer,
    );

    final BdixRouteResult result = await router().route(
      servers: <BdixServer>[media],
      health: <String, BdixProbeResult>{media.id: _health(media, reachable: true, latencyMs: 20)},
      titles: <String>['The Matrix'],
      year: 1999,
    );

    expect(result.useFallback, isTrue);
    expect(result.fallbackReason, BdixFallbackReason.noMatch);
  });
}
