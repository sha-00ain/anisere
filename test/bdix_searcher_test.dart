import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_site.dart';

void main() {
  test('finds the video file in a matching movie folder', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>[
          'The%20Matrix%20(1999)/',
          'Other%20Film%20(2001)/',
          'The.Matrix.Reloaded.2003.1080p/',
        ]),
        '10.0.0.5/Movies/The Matrix (1999)/': directoryIndex('/Movies/The Matrix (1999)/', <String>[
          'The.Matrix.1999.1080p.mkv',
          'poster.jpg',
          'subs.srt',
        ]),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    final List<BdixMatch> matches = await searcher.search(
      server,
      titles: <String>['The Matrix'],
      year: 1999,
      latencyMs: 12,
    );

    expect(matches.length, 1);
    expect(matches.single.label, 'Movies/The Matrix (1999)/The.Matrix.1999.1080p.mkv');
    expect(matches.single.url, endsWith('/The.Matrix.1999.1080p.mkv'));
    expect(matches.single.fileName, 'The.Matrix.1999.1080p.mkv');
    expect(matches.single.score, closeTo(1.0, 0.001));
    expect(matches.single.latencyMs, 12);
  });

  test('collects the episodes of a series from its season folders', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Series/': directoryIndex('/Series/', <String>['Breaking%20Bad/', 'Other%20Show/']),
        '10.0.0.5/Series/Breaking Bad/': directoryIndex('/Series/Breaking Bad/', <String>[
          'Season%201/',
          'Season%202/',
          'extras.txt',
        ]),
        '10.0.0.5/Series/Breaking Bad/Season 1/': directoryIndex('/Series/Breaking Bad/Season 1/', <String>[
          'Breaking.Bad.S01E01.mkv',
          'Breaking.Bad.S01E02.mkv',
        ]),
        '10.0.0.5/Series/Breaking Bad/Season 2/': directoryIndex('/Series/Breaking Bad/Season 2/', <String>[
          'Breaking.Bad.S02E01.mkv',
        ]),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Series/'],
    );

    final List<BdixMatch> matches =
        await searcher.search(server, titles: <String>['Breaking Bad']);

    expect(
      matches.map((BdixMatch m) => m.fileName).toSet(),
      <String>{'Breaking.Bad.S01E01.mkv', 'Breaking.Bad.S01E02.mkv', 'Breaking.Bad.S02E01.mkv'},
    );
    expect(matches.any((BdixMatch m) => m.label.contains('Season 2')), isTrue);
  });


  test('searches a modern HTML portal, submits GET search and resolves embedded media', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/': '<html><form action="/search" method="get"><input type="search" name="keyword"></form></html>',
        '10.0.0.5/search': '<html><a href="/watch/film-123">The Matrix (1999)</a></html>',
        '10.0.0.5/watch/film-123': '<html><video><source src="/streams/matrix.m3u8?token=ok"></video></html>',
      }),
    );
    const BdixServer server = BdixServer(name: 'Portal', baseUrl: 'http://10.0.0.5/');
    final List<BdixMatch> matches = await searcher.search(
      server, titles: <String>['The Matrix'], year: 1999,
    );
    expect(matches, hasLength(1));
    expect(matches.single.url, 'http://10.0.0.5/streams/matrix.m3u8?token=ok');
  });

  test('returns nothing when no folder matches', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
        '10.0.0.5/Movies/The Matrix (1999)/':
            directoryIndex('/Movies/The Matrix (1999)/', <String>['The.Matrix.1999.mkv']),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    final List<BdixMatch> matches = await searcher.search(server, titles: <String>['Frozen']);

    expect(matches, isEmpty);
  });

  test('looks inside category folders when the root has no match', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/': directoryIndex('/', <String>['Movies/', 'Series/']),
        '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
        '10.0.0.5/Movies/The Matrix (1999)/':
            directoryIndex('/Movies/The Matrix (1999)/', <String>['matrix.mkv']),
        '10.0.0.5/Series/': directoryIndex('/Series/', <String>['Some%20Show/']),
      }),
    );
    const BdixServer server = BdixServer(name: 'S', baseUrl: 'http://10.0.0.5/');

    final List<BdixMatch> matches =
        await searcher.search(server, titles: <String>['The Matrix'], year: 1999);

    expect(matches.single.fileName, 'matrix.mkv');
  });

  test('also searches the alternative titles', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Anime/': directoryIndex('/Anime/', <String>['Attack%20on%20Titan/']),
        '10.0.0.5/Anime/Attack on Titan/':
            directoryIndex('/Anime/Attack on Titan/', <String>['ep1.mkv']),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Anime/'],
    );

    final List<BdixMatch> matches = await searcher.search(
      server,
      titles: <String>['Shingeki no Kyojin', 'Attack on Titan'],
    );

    expect(matches.single.fileName, 'ep1.mkv');
  });

  test('never sends more requests than the per-server budget', () async {
    int requests = 0;
    final MockClient client = MockClient((http.Request request) async {
      requests++;
      return http.Response(
        directoryIndex(request.url.path, <String>['a/', 'b/', 'c/']),
        200,
      );
    });
    final BdixSearcher searcher = BdixSearcher(client: client, maxRequestsPerServer: 5);
    const BdixServer server = BdixServer(name: 'S', baseUrl: 'http://10.0.0.5/');

    final List<BdixMatch> matches = await searcher.search(server, titles: <String>['Nothing']);

    expect(matches, isEmpty);
    expect(requests, 5);
  });

  test('opens only the year folder that can hold the title when a folder has many sub-folders', () async {
    int requests = 0;
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(
        <String, String>{
          '10.0.0.5/': directoryIndex('/', <String>['Movies/']),
          '10.0.0.5/Movies/': directoryIndex(
            '/Movies/',
            <String>[for (int year = 1980; year <= 2025; year++) '$year/'],
          ),
          '10.0.0.5/Movies/1999/':
              directoryIndex('/Movies/1999/', <String>['The%20Matrix%20(1999)/']),
          '10.0.0.5/Movies/1999/The Matrix (1999)/':
              directoryIndex('/Movies/1999/The Matrix (1999)/', <String>['matrix.mkv']),
        },
        onRequest: () => requests++,
      ),
    );
    const BdixServer server = BdixServer(name: 'S', baseUrl: 'http://10.0.0.5/');

    final List<BdixMatch> matches =
        await searcher.search(server, titles: <String>['The Matrix'], year: 1999);

    expect(matches.single.label, 'Movies/1999/The Matrix (1999)/matrix.mkv');
    expect(requests, 4);
  });

  test('opens the letter folders a title can be filed under when a folder has many sub-folders', () async {
    final List<String> folders = <String>[
      '0-9/',
      for (final String letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) '$letter/',
      for (int i = 1; i <= 15; i++) 'Extra$i/',
    ];
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Movies/': directoryIndex('/Movies/', folders),
        '10.0.0.5/Movies/M/': directoryIndex('/Movies/M/', <String>['The%20Matrix%20(1999)/']),
        '10.0.0.5/Movies/M/The Matrix (1999)/':
            directoryIndex('/Movies/M/The Matrix (1999)/', <String>['matrix.mkv']),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    final List<BdixMatch> matches = await searcher.search(server, titles: <String>['The Matrix']);

    expect(matches.single.label, 'Movies/M/The Matrix (1999)/matrix.mkv');
  });

  test('finds files several folders below the matching folder', () async {
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(<String, String>{
        '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
        '10.0.0.5/Movies/The Matrix (1999)/':
            directoryIndex('/Movies/The Matrix (1999)/', <String>['Extras/']),
        '10.0.0.5/Movies/The Matrix (1999)/Extras/':
            directoryIndex('/Movies/The Matrix (1999)/Extras/', <String>['Disc1/']),
        '10.0.0.5/Movies/The Matrix (1999)/Extras/Disc1/':
            directoryIndex('/Movies/The Matrix (1999)/Extras/Disc1/', <String>['deep.mkv']),
      }),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    final List<BdixMatch> matches = await searcher.search(server, titles: <String>['The Matrix']);

    expect(matches.single.fileName, 'deep.mkv');
  });

  test('reuses downloaded listings, so a second search sends no request', () async {
    int requests = 0;
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(
        <String, String>{
          '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
          '10.0.0.5/Movies/The Matrix (1999)/':
              directoryIndex('/Movies/The Matrix (1999)/', <String>['matrix.mkv']),
        },
        onRequest: () => requests++,
      ),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    await searcher.search(server, titles: <String>['The Matrix']);
    final int first = requests;
    final List<BdixMatch> again = await searcher.search(server, titles: <String>['The Matrix']);
    final int afterSecond = requests;
    searcher.clearCache();
    await searcher.search(server, titles: <String>['The Matrix']);

    expect(first, 2);
    expect(afterSecond, first);
    expect(again.single.fileName, 'matrix.mkv');
    expect(requests, first * 2);
  });

  test('warmUp downloads the folder listings so the following search is served from memory', () async {
    int requests = 0;
    final BdixSearcher searcher = BdixSearcher(
      client: fakeSite(
        <String, String>{
          '10.0.0.5/Movies/': directoryIndex('/Movies/', <String>['The%20Matrix%20(1999)/']),
          '10.0.0.5/Movies/The Matrix (1999)/':
              directoryIndex('/Movies/The Matrix (1999)/', <String>['matrix.mkv']),
        },
        onRequest: () => requests++,
      ),
    );
    const BdixServer server = BdixServer(
      name: 'S',
      baseUrl: 'http://10.0.0.5/',
      paths: <String>['/Movies/'],
    );

    await searcher.warmUp(server);
    final int afterWarmUp = requests;
    final List<BdixMatch> matches = await searcher.search(server, titles: <String>['The Matrix']);

    expect(afterWarmUp, greaterThan(0));
    expect(requests, afterWarmUp);
    expect(matches.single.fileName, 'matrix.mkv');
  });
}
