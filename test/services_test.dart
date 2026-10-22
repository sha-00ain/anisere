import 'dart:convert';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('TmdbService parses trending movies and sends the api key', () async {
    late Uri requested;
    final MockClient client = MockClient((http.Request request) async {
      requested = request.url;
      return http.Response(
        jsonEncode(<String, dynamic>{
          'results': <dynamic>[
            <String, dynamic>{
              'id': 1,
              'title': 'One',
              'vote_average': 7.5,
              'release_date': '2020-01-01',
            },
          ],
        }),
        200,
      );
    });

    final TmdbService service = TmdbService(client: client, apiKey: 'KEY');
    final List<MediaModel> result = await service.trendingMovies();

    expect(result.single.title, 'One');
    expect(requested.queryParameters['api_key'], 'KEY');
    expect(requested.path, endsWith('/trending/movie/week'));
  });

  test('TmdbService throws MissingApiKeyException when the key is empty', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('{}', 200);
    });
    final TmdbService service = TmdbService(client: client, apiKey: '');

    await expectLater(service.trendingMovies(), throwsA(isA<MissingApiKeyException>()));
  });

  test('TmdbService turns an error response into an ApiException with the server message',
      () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{'status_message': 'Invalid API key'}),
        401,
      );
    });
    final TmdbService service = TmdbService(client: client, apiKey: 'BAD');

    await expectLater(
      service.popularSeries(),
      throwsA(
        isA<ApiException>()
            .having((ApiException e) => e.message, 'message', 'Invalid API key')
            .having((ApiException e) => e.statusCode, 'statusCode', 401),
      ),
    );
  });

  test('AniListService posts a GraphQL query and decodes UTF-8 titles', () async {
    late http.Request sent;
    final MockClient client = MockClient((http.Request request) async {
      sent = request;
      final String body = jsonEncode(<String, dynamic>{
        'data': <String, dynamic>{
          'Page': <String, dynamic>{
            'media': <dynamic>[
              <String, dynamic>{
                'id': 5,
                'title': <String, dynamic>{'english': '進撃の巨人'},
                'averageScore': 90,
              },
            ],
          },
        },
      });
      return http.Response.bytes(utf8.encode(body), 200);
    });

    final AniListService service = AniListService(client: client);
    final List<MediaModel> result = await service.trendingAnime();

    expect(sent.method, 'POST');
    expect(sent.body, contains('TRENDING_DESC'));
    expect(result.single.title, '進撃の巨人');
    expect(result.single.rating, closeTo(9.0, 0.001));
  });

  test('AniListService reports GraphQL errors', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'errors': <dynamic>[
            <String, dynamic>{'message': 'Not Found.'},
          ],
          'data': null,
        }),
        200,
      );
    });
    final AniListService service = AniListService(client: client);

    await expectLater(
      service.details(1),
      throwsA(isA<ApiException>().having((ApiException e) => e.message, 'message', 'Not Found.')),
    );
  });
}
