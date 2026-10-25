import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:http/http.dart' as http;

/// TVmaze API (TV series). No key needed.
class TvmazeService {
  TvmazeService({required this.client, this.baseUrl = 'https://api.tvmaze.com'});

  final http.Client client;
  final String baseUrl;

  /// The most popular shows of the first page, ordered by TVmaze's own popularity weight.
  Future<List<MediaModel>> popularSeries() async {
    final List<dynamic> data = await getJsonList(client, Uri.parse('$baseUrl/shows?page=0'));
    final List<Map<String, dynamic>> shows = <Map<String, dynamic>>[
      for (final dynamic item in data)
        if (item is Map<String, dynamic>) item,
    ]..sort((Map<String, dynamic> a, Map<String, dynamic> b) {
        final num weightA = (a['weight'] as num?) ?? 0;
        final num weightB = (b['weight'] as num?) ?? 0;
        return weightB.compareTo(weightA);
      });
    return <MediaModel>[for (final Map<String, dynamic> show in shows.take(20)) MediaModel.fromTvmaze(show)];
  }

  Future<List<MediaModel>> searchSeries(String query) async {
    final Uri uri = Uri.parse('$baseUrl/search/shows').replace(queryParameters: <String, String>{'q': query});
    final List<dynamic> data = await getJsonList(client, uri);
    return <MediaModel>[
      for (final dynamic item in data)
        if (item is Map<String, dynamic> && item['show'] is Map<String, dynamic>)
          MediaModel.fromTvmaze(item['show'] as Map<String, dynamic>),
    ];
  }

  Future<MediaModel> details(int id) async {
    final Map<String, dynamic> json = await getJson(client, Uri.parse('$baseUrl/shows/$id'));
    if (json['id'] is! int) {
      throw const ApiException('Show not found.');
    }
    return MediaModel.fromTvmaze(json);
  }
}
