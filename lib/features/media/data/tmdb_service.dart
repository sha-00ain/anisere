import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:http/http.dart' as http;

/// TMDB v3 REST API (movies and TV series).
class TmdbService {
  TmdbService({
    required this.client,
    required this.apiKey,
    this.baseUrl = 'https://api.themoviedb.org/3',
  });

  final http.Client client;
  final String apiKey;
  final String baseUrl;

  Future<List<MediaModel>> trendingMovies() =>
      _list('/trending/movie/week', MediaType.movie);

  Future<List<MediaModel>> popularSeries() => _list('/tv/popular', MediaType.series);

  Future<List<MediaModel>> popularMovies() => _list('/movie/popular', MediaType.movie);

  Future<List<MediaModel>> topRatedMovies() => _list('/movie/top_rated', MediaType.movie);

  Future<List<MediaModel>> topRatedSeries() => _list('/tv/top_rated', MediaType.series);

  /// TV dramas of one country (`KR`, `CN`, `JP`, `TH`, `TR`, `PK`, `IN`) or of the main drama
  /// countries together, from TMDB's discover endpoint.
  Future<List<MediaModel>> discoverDrama({String? country}) => _list(
        '/discover/tv',
        MediaType.series,
        extra: <String, String>{
          'sort_by': 'popularity.desc',
          'with_origin_country': country ?? 'KR|CN|JP|TH|TR|PK|IN',
          'with_genres': '18',
        },
      );

  Future<List<TmdbSeason>> seasons(int tvId) async {
    final Map<String, dynamic> json = await getJson(client, _uri('/tv/$tvId'));
    final List<dynamic> items = json['seasons'] as List<dynamic>? ?? const <dynamic>[];
    return <TmdbSeason>[
      for (final dynamic item in items)
        if (item is Map<String, dynamic>) TmdbSeason.fromJson(item),
    ];
  }

  Future<List<TmdbEpisode>> episodes(int tvId, int seasonNumber) async {
    final Map<String, dynamic> json = await getJson(client, _uri('/tv/$tvId/season/$seasonNumber'));
    final List<dynamic> items = json['episodes'] as List<dynamic>? ?? const <dynamic>[];
    return <TmdbEpisode>[
      for (final dynamic item in items)
        if (item is Map<String, dynamic>) TmdbEpisode.fromJson(item),
    ];
  }

  Future<List<MediaModel>> searchMovies(String query) =>
      _list('/search/movie', MediaType.movie, query: query);

  Future<List<MediaModel>> searchSeries(String query) =>
      _list('/search/tv', MediaType.series, query: query);

  Future<MediaModel> details(MediaType type, int id) async {
    final String path = type == MediaType.movie ? '/movie/$id' : '/tv/$id';
    final Map<String, dynamic> json = await getJson(client, _uri(path));
    return MediaModel.fromTmdb(json, type);
  }

  Future<List<MediaModel>> _list(String path, MediaType type, {String? query, Map<String, String> extra = const <String, String>{}}) async {
    final Map<String, dynamic> json = await getJson(
      client,
      _uri(path, <String, String>{if (query != null) 'query': query, ...extra}),
    );
    final List<dynamic> results = json['results'] as List<dynamic>? ?? const <dynamic>[];
    return results
        .map((dynamic item) => MediaModel.fromTmdb(item as Map<String, dynamic>, type))
        .toList();
  }

  Uri _uri(String path, [Map<String, String> extra = const <String, String>{}]) {
    if (apiKey.isEmpty) {
      throw MissingApiKeyException('TMDB');
    }
    return Uri.parse('$baseUrl$path').replace(
      queryParameters: <String, String>{
        'api_key': apiKey,
        'language': 'en-US',
        'include_adult': 'false',
        ...extra,
      },
    );
  }
}


class TmdbSeason {
  const TmdbSeason({required this.id, required this.name, required this.seasonNumber, this.episodeCount = 0});
  final int id;
  final String name;
  final int seasonNumber;
  final int episodeCount;
  factory TmdbSeason.fromJson(Map<String, dynamic> json) => TmdbSeason(
    id: json['id'] as int? ?? 0,
    name: json['name'] as String? ?? 'Season',
    seasonNumber: json['season_number'] as int? ?? 0,
    episodeCount: json['episode_count'] as int? ?? 0,
  );
}

class TmdbEpisode {
  const TmdbEpisode({required this.id, required this.name, required this.episodeNumber, this.overview = '', this.stillUrl});
  final int id;
  final String name;
  final int episodeNumber;
  final String overview;
  final String? stillUrl;
  factory TmdbEpisode.fromJson(Map<String, dynamic> json) {
    final String? still = json['still_path'] as String?;
    return TmdbEpisode(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? 'Episode',
      episodeNumber: json['episode_number'] as int? ?? 0,
      overview: json['overview'] as String? ?? '',
      stillUrl: still == null ? null : 'https://image.tmdb.org/t/p/w300$still',
    );
  }
}
