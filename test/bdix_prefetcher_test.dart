import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_source.dart';

BdixRouteResult _result() {
  return const BdixRouteResult(
    matches: <BdixMatch>[],
    checkedServers: 0,
    reachableServers: 0,
    fallbackReason: BdixFallbackReason.noServers,
  );
}

const MediaModel _other = MediaModel(
  source: MetadataSource.tmdb,
  type: MediaType.movie,
  sourceId: 2,
  title: 'Other',
);

void main() {
  test('route shares one running search and remembers the answer', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      run: (MediaModel media) async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _result();
      },
    );

    final Future<BdixRouteResult> first = prefetcher.route(demoMedia);
    final Future<BdixRouteResult> second = prefetcher.route(demoMedia);
    await Future.wait(<Future<BdixRouteResult>>[first, second]);
    await prefetcher.route(demoMedia);

    expect(runs, 1);
  });

  test('a prefetch started earlier is used by route', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      run: (MediaModel media) async {
        runs++;
        return _result();
      },
    );

    prefetcher.prefetch(demoMedia);
    await prefetcher.route(demoMedia);

    expect(runs, 1);
  });

  test('a failed search is not remembered', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      run: (MediaModel media) async {
        runs++;
        if (runs == 1) {
          throw const ApiException('boom');
        }
        return _result();
      },
    );

    await expectLater(prefetcher.route(demoMedia), throwsA(isA<ApiException>()));
    await Future<void>.delayed(Duration.zero);
    await prefetcher.route(demoMedia);

    expect(runs, 2);
  });

  test('an answer is searched again after the time to live', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      ttl: const Duration(milliseconds: 20),
      run: (MediaModel media) async {
        runs++;
        return _result();
      },
    );

    await prefetcher.route(demoMedia);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await prefetcher.route(demoMedia);

    expect(runs, 2);
  });

  test('clear forgets the answers', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      run: (MediaModel media) async {
        runs++;
        return _result();
      },
    );

    await prefetcher.route(demoMedia);
    prefetcher.clear();
    await prefetcher.route(demoMedia);

    expect(runs, 2);
  });

  test('prefetch skips titles while the allowed number of searches are running', () async {
    int runs = 0;
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      maxParallel: 1,
      run: (MediaModel media) async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return _result();
      },
    );

    prefetcher.prefetch(demoMedia);
    prefetcher.prefetch(_other);
    expect(runs, 1);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    prefetcher.prefetch(_other);

    expect(runs, 2);
  });

  test('prefetch never throws when the search fails', () async {
    final BdixPrefetcher prefetcher = BdixPrefetcher(
      run: (MediaModel media) async => throw const ApiException('down'),
    );

    prefetcher.prefetch(demoMedia);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  });
}
