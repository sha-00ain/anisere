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

  Future<List<MediaModel>> searchMovies(String query) =>
      _list('/search/movie', MediaType.movie, query: query);

  Future<List<MediaModel>> searchSeries(String query) =>
      _list('/search/tv', MediaType.series, query: query);

  Future<MediaModel> details(MediaType type, int id) async {
    final String path = type == MediaType.movie ? '/movie/$id' : '/tv/$id';
    final Map<String, dynamic> json = await getJson(client, _uri(path));
    return MediaModel.fromTmdb(json, type);
  }

  Future<List<MediaModel>> _list(String path, MediaType type, {String? query}) async {
    final Map<String, dynamic> json = await getJson(
      client,
      _uri(path, <String, String>{if (query != null) 'query': query}),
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
