import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/bdix_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_source.dart';

void main() {
  const BdixServer server = BdixServer(name: 'Lab', baseUrl: 'http://10.0.0.5/');

  test('BDIX matches become streams', () async {
    final BdixSourceProvider provider = BdixSourceProvider(
      route: (MediaModel media) async => const BdixRouteResult(
        matches: <BdixMatch>[
          BdixMatch(
            server: server,
            label: 'Movies/The Matrix/matrix.mkv',
            url: 'http://10.0.0.5/Movies/The%20Matrix/matrix.mkv',
            score: 1,
          ),
        ],
        checkedServers: 1,
        reachableServers: 1,
      ),
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);

    expect(streams.single.label, 'matrix.mkv • Lab');
    expect(streams.single.url, 'http://10.0.0.5/Movies/The%20Matrix/matrix.mkv');
    expect(provider.id, 'bdix');
    expect(provider.priority, 70);
  });

  test('a BDIX miss is reported with the reason', () async {
    final BdixSourceProvider provider = BdixSourceProvider(
      route: (MediaModel media) async => const BdixRouteResult(
        matches: <BdixMatch>[],
        checkedServers: 0,
        reachableServers: 0,
        fallbackReason: BdixFallbackReason.noServers,
      ),
    );

    await expectLater(
      provider.resolve(demoMedia),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.message,
          'message',
          'No BDIX servers are set up.',
        ),
      ),
    );
  });

  test('BDIX streams carry browser headers and a mirror group', () async {
    final BdixSourceProvider provider = BdixSourceProvider(
      route: (MediaModel media) async => const BdixRouteResult(
        matches: <BdixMatch>[
          BdixMatch(
            server: server,
            label: 'Movies/The Matrix/Matrix.MKV',
            url: 'http://10.0.0.5/Movies/The%20Matrix/Matrix.MKV',
            score: 1,
          ),
        ],
        checkedServers: 1,
        reachableServers: 1,
      ),
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);

    expect(streams.single.headers['Referer'], 'http://10.0.0.5/');
    expect(streams.single.headers['User-Agent'], browserUserAgent);
    expect(streams.single.group, 'matrix.mkv');
  });
}
