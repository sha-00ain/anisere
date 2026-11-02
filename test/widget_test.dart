import 'package:anisere/app.dart';
import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/torrent/application/torrent_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_torrent_engine.dart';

/// Keeps the BDIX tab away from shared_preferences and the network during widget tests.
class _EmptyBdixServers extends BdixServers {
  @override
  Future<List<BdixServer>> build() async => const <BdixServer>[];
}

MediaModel _sample(String title, MediaType type) {
  return MediaModel(
    source: type == MediaType.anime ? MetadataSource.anilist : MetadataSource.tmdb,
    type: type,
    sourceId: 1,
    title: title,
    rating: 8.1,
    year: 2024,
  );
}

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('home shows the three carousels and the bottom navigation', (
    WidgetTester tester,
  ) async {
    _useTallScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        retry: (int retryCount, Object error) => null,
        overrides: [
          bdixServersProvider.overrideWith(_EmptyBdixServers.new),
          torrentEngineProvider.overrideWithValue(FakeTorrentEngine()),
          trendingAnimeProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Anime', MediaType.anime)],
          ),
          trendingMoviesProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Movie', MediaType.movie)],
          ),
          popularSeriesProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Series', MediaType.series)],
          ),
        ],
        child: const AniSereApp(),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Trending Anime'), findsOneWidget);
    expect(find.text('Trending Movies'), findsOneWidget);
    expect(find.text('Popular Series'), findsOneWidget);
    expect(find.text('Sample Anime'), findsOneWidget);
    expect(find.text('Sample Movie'), findsOneWidget);
    expect(find.text('Sample Series'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Search'), findsWidgets);
    expect(find.text('BDIX'), findsWidgets);
    expect(find.text('Torrents'), findsWidgets);
  });

  testWidgets('a failing section shows its error message and a retry button', (
    WidgetTester tester,
  ) async {
    _useTallScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        retry: (int retryCount, Object error) => null,
        overrides: [
          bdixServersProvider.overrideWith(_EmptyBdixServers.new),
          torrentEngineProvider.overrideWithValue(FakeTorrentEngine()),
          trendingAnimeProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Anime', MediaType.anime)],
          ),
          trendingMoviesProvider.overrideWith(
            (ref) async => throw const ApiException('boom'),
          ),
          popularSeriesProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Series', MediaType.series)],
          ),
        ],
        child: const AniSereApp(),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('boom'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Sample Anime'), findsOneWidget);
    expect(find.text('Sample Series'), findsOneWidget);
  });

  testWidgets('a tab is built when it is first opened', (WidgetTester tester) async {
    _useTallScreen(tester);

    await tester.pumpWidget(
      ProviderScope(
        retry: (int retryCount, Object error) => null,
        overrides: [
          bdixServersProvider.overrideWith(_EmptyBdixServers.new),
          torrentEngineProvider.overrideWithValue(FakeTorrentEngine()),
          trendingAnimeProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Anime', MediaType.anime)],
          ),
          trendingMoviesProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Movie', MediaType.movie)],
          ),
          popularSeriesProvider.overrideWith(
            (ref) async => <MediaModel>[_sample('Sample Series', MediaType.series)],
          ),
        ],
        child: const AniSereApp(),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('No BDIX servers yet.'), findsNothing);

    await tester.tap(find.text('BDIX').first);
    await tester.pump();
    await tester.pump();

    expect(find.text('No BDIX servers yet.'), findsOneWidget);
  });
}
