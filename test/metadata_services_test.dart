import 'dart:convert';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/jikan_service.dart';
import 'package:anisere/features/media/data/kitsu_service.dart';
import 'package:anisere/features/media/data/media_repository.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/data/tvmaze_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) {
  return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

void main() {
  test('JikanService reads the data list and sends the query', () async {
    late Uri requested;
    final JikanService service = JikanService(
      client: MockClient((http.Request request) async {
        requested = request.url;
        return _json(<String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{'mal_id': 1, 'title': 'Cowboy Bebop'},
          ],
        });
      }),
    );

    final List<MediaModel> result = await service.searchAnime('bebop');

    expect(result.single.title, 'Cowboy Bebop');
    expect(requested.path, '/v4/anime');
    expect(requested.queryParameters['q'], 'bebop');
    expect(requested.queryParameters['sfw'], 'true');
  });

  test('KitsuService asks for JSON:API and encodes the text filter', () async {
    late http.Request sent;
    final KitsuService service = KitsuService(
      client: MockClient((http.Request request) async {
        sent = request;
        return _json(<String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{
              'id': '1',
              'attributes': <String, dynamic>{'canonicalTitle': 'Cowboy Bebop'},
            },
          ],
        });
      }),
    );

    final List<MediaModel> result = await service.searchAnime('bebop');

    expect(result.single.title, 'Cowboy Bebop');
    expect(sent.headers['Accept'], 'application/vnd.api+json');
    expect(sent.url.queryParameters['filter[text]'], 'bebop');
  });

  test('TvmazeService sorts popular shows by weight and unwraps search results', () async {
    final TvmazeService popular = TvmazeService(
      client: MockClient((http.Request request) async {
        return _json(<dynamic>[
          <String, dynamic>{'id': 1, 'name': 'Low', 'weight': 10},
          <String, dynamic>{'id': 2, 'name': 'High', 'weight': 99},
        ]);
      }),
    );
    final TvmazeService search = TvmazeService(
      client: MockClient((http.Request request) async {
        return _json(<dynamic>[
          <String, dynamic>{
            'score': 1.0,
            'show': <String, dynamic>{'id': 3, 'name': 'Found'},
          },
        ]);
      }),
    );

    final List<MediaModel> top = await popular.popularSeries();
    final List<MediaModel> found = await search.searchSeries('found');

    expect(top.map((MediaModel m) => m.title), <String>['High', 'Low']);
    expect(found.single.title, 'Found');
  });

  test('the repository falls back from AniList to Jikan, and from TMDB to TVmaze', () async {
    final MockClient failing = MockClient((http.Request request) async {
      return http.Response('server error', 500);
    });
    final MediaRepository repository = MediaRepository(
      tmdb: TmdbService(client: failing, apiKey: ''),
      anilist: AniListService(client: failing),
      jikan: JikanService(
        client: MockClient((http.Request request) async {
          return _json(<String, dynamic>{
            'data': <dynamic>[
              <String, dynamic>{'mal_id': 5, 'title': 'From Jikan'},
            ],
          });
        }),
      ),
      kitsu: KitsuService(client: failing),
      tvmaze: TvmazeService(
        client: MockClient((http.Request request) async {
          return _json(<dynamic>[
            <String, dynamic>{
              'score': 1.0,
              'show': <String, dynamic>{'id': 7, 'name': 'From TVmaze'},
            },
          ]);
        }),
      ),
    );

    final List<MediaModel> anime = await repository.search(MediaType.anime, 'x');
    final List<MediaModel> series = await repository.search(MediaType.series, 'x');

    expect(anime.single.title, 'From Jikan');
    expect(series.single.title, 'From TVmaze');
  });

  test('the repository reports the first error when every source fails', () async {
    final MockClient failing = MockClient((http.Request request) async {
      return http.Response('server error', 500);
    });
    final MediaRepository repository = MediaRepository(
      tmdb: TmdbService(client: failing, apiKey: ''),
      anilist: AniListService(client: failing),
      jikan: JikanService(client: failing),
      kitsu: KitsuService(client: failing),
      tvmaze: TvmazeService(client: failing),
    );

    await expectLater(
      repository.popularSeries(),
      throwsA(isA<MissingApiKeyException>()),
    );
    await expectLater(
      repository.trendingAnime(),
      throwsA(isA<ApiException>().having((ApiException e) => e.statusCode, 'statusCode', 500)),
    );
  });

  test('the repository sends details to the API the title came from', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.host == 'api.tvmaze.com') {
        return _json(<String, dynamic>{'id': 7, 'name': 'Show seven'});
      }
      return http.Response('unexpected', 500);
    });
    final MediaRepository repository = MediaRepository(
      tmdb: TmdbService(client: client, apiKey: 'k'),
      anilist: AniListService(client: client),
      jikan: JikanService(client: client),
      kitsu: KitsuService(client: client),
      tvmaze: TvmazeService(client: client),
    );

    final MediaModel details = await repository.details(
      (source: MetadataSource.tvmaze, type: MediaType.series, id: 7),
    );

    expect(details.title, 'Show seven');
  });
}
