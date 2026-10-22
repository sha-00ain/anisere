import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:http/http.dart' as http;

const String _mediaFields = '''
id
title { romaji english native }
description(asHtml: false)
coverImage { large extraLarge }
bannerImage
averageScore
genres
episodes
status
seasonYear
startDate { year }
''';

const String _trendingQuery = r'''
query ($page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
''' + _mediaFields + '''
    }
  }
}
''';

const String _searchQuery = r'''
query ($search: String, $perPage: Int) {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, search: $search, sort: SEARCH_MATCH, isAdult: false) {
''' + _mediaFields + '''
    }
  }
}
''';

const String _detailsQuery = r'''
query ($id: Int) {
  Media(id: $id, type: ANIME) {
''' + _mediaFields + '''
  }
}
''';

/// AniList GraphQL API (anime).
class AniListService {
  AniListService({
    required this.client,
    this.endpoint = 'https://graphql.anilist.co',
  });

  final http.Client client;
  final String endpoint;

  Future<List<MediaModel>> trendingAnime({int perPage = 20}) =>
      _page(_trendingQuery, <String, Object?>{'page': 1, 'perPage': perPage});

  Future<List<MediaModel>> searchAnime(String query, {int perPage = 20}) =>
      _page(_searchQuery, <String, Object?>{'search': query, 'perPage': perPage});

  Future<MediaModel> details(int id) async {
    final Map<String, dynamic> json = await _post(
      _detailsQuery,
      <String, Object?>{'id': id},
    );
    final Map<String, dynamic>? data = json['data'] as Map<String, dynamic>?;
    final Map<String, dynamic>? media = data?['Media'] as Map<String, dynamic>?;
    if (media == null) {
      throw const ApiException('Anime not found.');
    }
    return MediaModel.fromAniList(media);
  }

  Future<List<MediaModel>> _page(String query, Map<String, Object?> variables) async {
    final Map<String, dynamic> json = await _post(query, variables);
    final Map<String, dynamic>? data = json['data'] as Map<String, dynamic>?;
    final Map<String, dynamic>? page = data?['Page'] as Map<String, dynamic>?;
    final List<dynamic> media = page?['media'] as List<dynamic>? ?? const <dynamic>[];
    return media
        .map((dynamic item) => MediaModel.fromAniList(item as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> _post(String query, Map<String, Object?> variables) async {
    final Map<String, dynamic> json = await postJson(
      client,
      Uri.parse(endpoint),
      <String, Object?>{'query': query, 'variables': variables},
    );
    if (json['data'] == null) {
      throw ApiException(_firstGraphQlError(json) ?? 'Unexpected response from AniList.');
    }
    return json;
  }

  String? _firstGraphQlError(Map<String, dynamic> json) {
    final Object? errors = json['errors'];
    if (errors is List<dynamic> && errors.isNotEmpty) {
      final Object? first = errors.first;
      if (first is Map<String, dynamic> && first['message'] != null) {
        return first['message'].toString();
      }
    }
    return null;
  }
}
