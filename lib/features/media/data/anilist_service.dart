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

const String _popularQuery = r'''
query ($page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    media(type: ANIME, sort: POPULARITY_DESC, isAdult: false) {
''' + _mediaFields + '''
    }
  }
}
''';

const String _seasonalQuery = r'''
query ($season: MediaSeason, $seasonYear: Int, $perPage: Int) {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, season: $season, seasonYear: $seasonYear, sort: POPULARITY_DESC, isAdult: false) {
''' + _mediaFields + '''
    }
  }
}
''';

const String _upcomingQuery = r'''
query ($perPage: Int) {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, status: NOT_YET_RELEASED, sort: POPULARITY_DESC, isAdult: false) {
''' + _mediaFields + '''
    }
  }
}
''';

const String _genreQuery = r'''
query ($genre: String, $perPage: Int) {
  Page(page: 1, perPage: $perPage) {
    media(type: ANIME, genre: $genre, sort: POPULARITY_DESC, isAdult: false) {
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

const String _franchiseQuery = r'''
query ($id: Int) {
  Media(id: $id, type: ANIME) {
''' + _mediaFields + '''
    format
    startDate { month day }
    relations {
      edges {
        relationType
        node { id type format }
      }
    }
  }
}
''';

/// One entry of an anime franchise: a season, a movie, an OVA, a side story...
class AnimeEntry {
  const AnimeEntry({required this.media, required this.format, required this.sortKey});

  final MediaModel media;

  /// AniList format: TV, TV_SHORT, MOVIE, OVA, ONA, SPECIAL...
  final String format;

  /// Start date as `yyyymmdd`, to list entries in the order they came out.
  final int sortKey;

  bool get isSeason => format == 'TV' || format == 'TV_SHORT';
}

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

  Future<List<MediaModel>> popularAnime({int perPage = 20}) =>
      _page(_popularQuery, <String, Object?>{'page': 1, 'perPage': perPage});

  Future<List<MediaModel>> seasonalAnime({String? season, int? year, int perPage = 20}) {
    final DateTime now = DateTime.now();
    final String currentSeason = season ?? _calculateCurrentSeason(now.month);
    final int currentYear = year ?? now.year;
    return _page(_seasonalQuery, <String, Object?>{
      'season': currentSeason,
      'seasonYear': currentYear,
      'perPage': perPage,
    });
  }

  Future<List<MediaModel>> upcomingAnime({int perPage = 20}) =>
      _page(_upcomingQuery, <String, Object?>{'perPage': perPage});

  Future<List<MediaModel>> animeByGenre(String genre, {int perPage = 20}) =>
      _page(_genreQuery, <String, Object?>{'genre': genre, 'perPage': perPage});

  static String _calculateCurrentSeason(int month) {
    if (month >= 1 && month <= 3) return 'WINTER';
    if (month >= 4 && month <= 6) return 'SPRING';
    if (month >= 7 && month <= 9) return 'SUMMER';
    return 'FALL';
  }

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

  /// The related entries of an anime (sequels, prequels, side stories, spin-offs, movies, OVAs),
  /// oldest first. Starts at [id] and follows the relations, at most [maxEntries] entries.
  Future<List<AnimeEntry>> franchise(int id, {int maxEntries = 14}) async {
    const Set<String> followed = <String>{
      'SEQUEL', 'PREQUEL', 'SIDE_STORY', 'SPIN_OFF', 'ALTERNATIVE', 'PARENT', //
    };
    final Map<int, AnimeEntry> found = <int, AnimeEntry>{};
    final List<int> queue = <int>[id];
    final Set<int> seen = <int>{id};
    while (queue.isNotEmpty && found.length < maxEntries) {
      final int current = queue.removeAt(0);
      final Map<String, dynamic> json = await _post(_franchiseQuery, <String, Object?>{'id': current});
      final Map<String, dynamic>? data = json['data'] as Map<String, dynamic>?;
      final Map<String, dynamic>? media = data?['Media'] as Map<String, dynamic>?;
      if (media == null) {
        continue;
      }
      final String format = media['format'] as String? ?? '';
      if (format != 'MUSIC' || current == id) {
        final Map<String, dynamic>? start = media['startDate'] as Map<String, dynamic>?;
        final int sortKey = ((start?['year'] as int?) ?? 9999) * 10000 +
            ((start?['month'] as int?) ?? 0) * 100 +
            ((start?['day'] as int?) ?? 0);
        found[current] = AnimeEntry(
          media: MediaModel.fromAniList(media),
          format: format,
          sortKey: sortKey,
        );
      }
      final Map<String, dynamic>? relations = media['relations'] as Map<String, dynamic>?;
      final List<dynamic> edges = relations?['edges'] as List<dynamic>? ?? const <dynamic>[];
      for (final dynamic edge in edges) {
        if (edge is! Map<String, dynamic>) {
          continue;
        }
        final Object? node = edge['node'];
        if (node is! Map<String, dynamic> ||
            node['type'] != 'ANIME' ||
            !followed.contains(edge['relationType']) ||
            node['format'] == 'MUSIC') {
          continue;
        }
        final int? nodeId = node['id'] as int?;
        if (nodeId != null && seen.add(nodeId)) {
          queue.add(nodeId);
        }
      }
    }
    final List<AnimeEntry> entries = found.values.toList()
      ..sort((AnimeEntry a, AnimeEntry b) => a.sortKey.compareTo(b.sortKey));
    return entries;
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
