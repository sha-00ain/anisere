import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:http/http.dart' as http;

/// Kitsu API (anime). No key needed.
class KitsuService {
  KitsuService({required this.client, this.baseUrl = 'https://kitsu.io/api/edge'});

  static const Map<String, String> _headers = <String, String>{
    'Accept': 'application/vnd.api+json',
  };

  final http.Client client;
  final String baseUrl;

  Future<List<MediaModel>> trendingAnime() =>
      _list('/trending/anime', <String, String>{'limit': '20'});

  Future<List<MediaModel>> searchAnime(String query) => _list(
        '/anime',
        <String, String>{'filter[text]': query, 'page[limit]': '20'},
      );

  Future<MediaModel> details(int id) async {
    final Map<String, dynamic> json =
        await getJson(client, Uri.parse('$baseUrl/anime/$id'), headers: _headers);
    final Object? data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Anime not found.');
    }
    return MediaModel.fromKitsu(data);
  }

  Future<List<MediaModel>> _list(String path, Map<String, String> params) async {
    final Uri uri = Uri.parse('$baseUrl$path').replace(queryParameters: params);
    final Map<String, dynamic> json = await getJson(client, uri, headers: _headers);
    final List<dynamic> data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    return <MediaModel>[
      for (final dynamic item in data)
        if (item is Map<String, dynamic>) MediaModel.fromKitsu(item),
    ];
  }
}
