import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:http/http.dart' as http;

/// Jikan v4, the unofficial MyAnimeList API (anime). No key needed.
class JikanService {
  JikanService({required this.client, this.baseUrl = 'https://api.jikan.moe/v4'});

  final http.Client client;
  final String baseUrl;

  Future<List<MediaModel>> trendingAnime() => _list(
        '/top/anime',
        <String, String>{'filter': 'airing', 'limit': '20', 'sfw': 'true'},
      );

  Future<List<MediaModel>> searchAnime(String query) => _list(
        '/anime',
        <String, String>{'q': query, 'limit': '20', 'sfw': 'true'},
      );

  Future<MediaModel> details(int id) async {
    final Map<String, dynamic> json = await getJson(client, Uri.parse('$baseUrl/anime/$id'));
    final Object? data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Anime not found.');
    }
    return MediaModel.fromJikan(data);
  }

  Future<List<MediaModel>> _list(String path, Map<String, String> params) async {
    final Uri uri = Uri.parse('$baseUrl$path').replace(queryParameters: params);
    final Map<String, dynamic> json = await getJson(client, uri);
    final List<dynamic> data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    return <MediaModel>[
      for (final dynamic item in data)
        if (item is Map<String, dynamic>) MediaModel.fromJikan(item),
    ];
  }
}
