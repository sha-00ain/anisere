import 'dart:convert';

import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/embed_catalog_sources.dart';
import 'package:anisere/features/sources/data/tmdb_anime_mapper.dart';
import 'package:anisere/features/sources/data/tmdb_mapped_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

const MediaModel _anime = MediaModel(
  source: MetadataSource.anilist,
  type: MediaType.anime,
  sourceId: 21,
  title: 'One Piece',
  episodeNumber: 7,
);

TmdbService _service(List<Uri> requests, {List<Map<String, dynamic>>? tv, List<Map<String, dynamic>>? movies}) {
  return TmdbService(
    apiKey: 'key',
    client: MockClient((http.Request request) async {
      requests.add(request.url);
      if (request.url.path.endsWith('/search/tv')) {
        return _json(<String, dynamic>{'results': tv ?? <dynamic>[]});
      }
      if (request.url.path.endsWith('/search/movie')) {
        return _json(<String, dynamic>{'results': movies ?? <dynamic>[]});
      }
      if (request.url.path.endsWith('/tv/1')) {
        return _json(<String, dynamic>{
          'seasons': <dynamic>[
            <String, dynamic>{'id': 1, 'name': 'S1', 'season_number': 1, 'episode_count': 12},
            <String, dynamic>{'id': 2, 'name': 'S2', 'season_number': 2, 'episode_count': 12},
          ],
        });
      }
      return http.Response('not found', 404);
    }),
  );
}

void main() {
  test('seasonFromTitle reads the season written in a title', () {
    expect(TmdbAnimeMapper.seasonFromTitle('Show Season 2'), 2);
    expect(TmdbAnimeMapper.seasonFromTitle('Show 3rd Season'), 3);
    expect(TmdbAnimeMapper.seasonFromTitle('Show S4'), 4);
    expect(TmdbAnimeMapper.seasonFromTitle('Show'), isNull);
  });

  test('needsMapping is true only for anime without a TMDB id', () {
    expect(TmdbAnimeMapper.needsMapping(_anime), isTrue);
    expect(
      TmdbAnimeMapper.needsMapping(
        const MediaModel(source: MetadataSource.tmdb, type: MediaType.series, sourceId: 1, title: 'x'),
      ),
      isFalse,
    );
  });

  test('maps an anime to the TMDB series with the same title and keeps the episode', () async {
    final List<Uri> requests = <Uri>[];
    final TmdbAnimeMapper mapper = TmdbAnimeMapper(
      tmdb: _service(requests, tv: <Map<String, dynamic>>[
        <String, dynamic>{'id': 99, 'name': 'Unrelated Show'},
        <String, dynamic>{'id': 37854, 'name': 'One Piece', 'original_name': 'ONE PIECE'},
      ]),
    );

    final MediaModel? mapped = await mapper.map(_anime);

    expect(mapped?.source, MetadataSource.tmdb);
    expect(mapped?.type, MediaType.series);
    expect(mapped?.sourceId, 37854);
    expect(mapped?.seasonNumber, 1);
    expect(mapped?.episodeNumber, 7);
  });

  test('looks a title up once and shares the result', () async {
    final List<Uri> requests = <Uri>[];
    final TmdbAnimeMapper mapper = TmdbAnimeMapper(
      tmdb: _service(requests, tv: <Map<String, dynamic>>[
        <String, dynamic>{'id': 5, 'name': 'One Piece'},
      ]),
    );

    await Future.wait(<Future<MediaModel?>>[mapper.map(_anime), mapper.map(_anime)]);

    expect(requests.where((Uri u) => u.path.endsWith('/search/tv')).length, 1);
  });

  test('returns null when TMDB has nothing that looks like the title', () async {
    final TmdbAnimeMapper mapper = TmdbAnimeMapper(
      tmdb: _service(<Uri>[], tv: <Map<String, dynamic>>[
        <String, dynamic>{'id': 1, 'name': 'Completely Different'},
      ]),
    );

    expect(await mapper.map(_anime), isNull);
  });

  test('a one-episode anime is matched to a TMDB movie first', () async {
    final TmdbAnimeMapper mapper = TmdbAnimeMapper(
      tmdb: _service(<Uri>[], movies: <Map<String, dynamic>>[
        <String, dynamic>{'id': 55, 'title': 'Your Name'},
      ]),
    );

    final MediaModel? mapped = await mapper.map(
      const MediaModel(
        source: MetadataSource.anilist,
        type: MediaType.anime,
        sourceId: 1,
        title: 'Your Name',
        episodeCount: 1,
      ),
    );

    expect(mapped?.type, MediaType.movie);
    expect(mapped?.sourceId, 55);
  });

  test('TmdbMappedSource plays anime through the embed server and TMDB titles directly', () async {
    final TmdbAnimeMapper mapper = TmdbAnimeMapper(
      tmdb: _service(<Uri>[], tv: <Map<String, dynamic>>[
        <String, dynamic>{'id': 37854, 'name': 'One Piece'},
      ]),
    );
    final TmdbMappedSource source =
        TmdbMappedSource(inner: const VidFastSourceProvider(), mapper: mapper);

    expect(source.id, 'vidfast');
    expect(source.instant, isTrue);
    expect(source.supports(_anime), isTrue);

    final streams = await source.resolve(_anime);
    expect(streams.single.url, 'https://vidfast.pro/tv/37854/1/7?autoPlay=true');

    const MediaModel movie =
        MediaModel(source: MetadataSource.tmdb, type: MediaType.movie, sourceId: 550, title: 'Movie');
    expect((await source.resolve(movie)).single.url, 'https://vidfast.pro/movie/550?autoPlay=true');
  });
}
