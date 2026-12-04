/// Which metadata API a [MediaModel] came from.
enum MetadataSource { tmdb, anilist, jikan, kitsu, tvmaze }

enum MediaType {
  movie('Movie'),
  series('TV Series'),
  anime('Anime');

  const MediaType(this.label);

  final String label;
}

/// Identifies one title on one metadata API (value equality, usable as a provider key).
typedef MediaRef = ({MetadataSource source, MediaType type, int id});

const String _tmdbPosterBase = 'https://image.tmdb.org/t/p/w342';
const String _tmdbBackdropBase = 'https://image.tmdb.org/t/p/w780';

/// Unified model for movies, TV series and anime, parsed from TMDB or AniList.
class MediaModel {
  const MediaModel({
    required this.source,
    required this.type,
    required this.sourceId,
    required this.title,
    this.originalTitle,
    this.altTitles = const <String>[],
    this.overview = '',
    this.posterUrl,
    this.backdropUrl,
    this.rating = 0,
    this.genres = const <String>[],
    this.year,
    this.episodeCount,
    this.status,
    this.seasonNumber,
    this.episodeNumber,
  });

  factory MediaModel.fromTmdb(Map<String, dynamic> json, MediaType type) {
    final bool isMovie = type == MediaType.movie;
    final String title =
        (isMovie ? json['title'] : json['name']) as String? ?? 'Untitled';
    final String? originalTitle =
        (isMovie ? json['original_title'] : json['original_name']) as String?;
    final String? date =
        (isMovie ? json['release_date'] : json['first_air_date']) as String?;
    final int? year =
        (date != null && date.length >= 4) ? int.tryParse(date.substring(0, 4)) : null;

    final List<dynamic> genreList = json['genres'] as List<dynamic>? ?? const <dynamic>[];
    final List<String> genres = genreList
        .map((dynamic g) => (g as Map<String, dynamic>)['name'] as String)
        .toList();

    final String? poster = json['poster_path'] as String?;
    final String? backdrop = json['backdrop_path'] as String?;

    return MediaModel(
      source: MetadataSource.tmdb,
      type: type,
      sourceId: json['id'] as int,
      title: title,
      originalTitle: originalTitle,
      altTitles: <String>[
        if (originalTitle != null && originalTitle.isNotEmpty && originalTitle != title)
          originalTitle,
      ],
      overview: (json['overview'] as String?) ?? '',
      posterUrl: poster == null ? null : '$_tmdbPosterBase$poster',
      backdropUrl: backdrop == null ? null : '$_tmdbBackdropBase$backdrop',
      rating: (json['vote_average'] as num?)?.toDouble() ?? 0,
      genres: genres,
      year: year,
      episodeCount: json['number_of_episodes'] as int?,
      status: json['status'] as String?,
    );
  }

  factory MediaModel.fromAniList(Map<String, dynamic> json) {
    final Map<String, dynamic> titles =
        json['title'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final String title =
        _firstNonEmpty(<Object?>[titles['english'], titles['romaji'], titles['native']]) ??
            'Untitled';

    final Map<String, dynamic>? cover = json['coverImage'] as Map<String, dynamic>?;
    final String? poster = (cover?['large'] ?? cover?['extraLarge']) as String?;

    final Map<String, dynamic>? start = json['startDate'] as Map<String, dynamic>?;
    final int? year = (json['seasonYear'] as int?) ?? (start?['year'] as int?);

    final List<dynamic> genreList = json['genres'] as List<dynamic>? ?? const <dynamic>[];
    final List<String> genres = genreList.map((dynamic g) => g.toString()).toList();

    return MediaModel(
      source: MetadataSource.anilist,
      type: MediaType.anime,
      sourceId: json['id'] as int,
      title: title,
      originalTitle: titles['native'] as String?,
      altTitles: <String>{
        for (final Object? name in <Object?>[titles['english'], titles['romaji'], titles['native']])
          if (name is String && name.isNotEmpty && name != title) name,
      }.toList(),
      overview: _stripHtml(json['description'] as String?),
      posterUrl: poster,
      backdropUrl: json['bannerImage'] as String?,
      rating: ((json['averageScore'] as num?) ?? 0) / 10,
      genres: genres,
      year: year,
      episodeCount: json['episodes'] as int?,
      status: _prettyStatus(json['status'] as String?),
    );
  }

  /// Jikan (MyAnimeList) anime entry.
  factory MediaModel.fromJikan(Map<String, dynamic> json) {
    final String title =
        _firstNonEmpty(<Object?>[json['title_english'], json['title'], json['title_japanese']]) ??
            'Untitled';
    final List<dynamic> genreList = json['genres'] as List<dynamic>? ?? const <dynamic>[];
    return MediaModel(
      source: MetadataSource.jikan,
      type: MediaType.anime,
      sourceId: json['mal_id'] as int,
      title: title,
      originalTitle: json['title_japanese'] as String?,
      altTitles: _otherNames(
        <Object?>[json['title_english'], json['title'], json['title_japanese']],
        title,
      ),
      overview: (json['synopsis'] as String?) ?? '',
      posterUrl: (_dig(json, <String>['images', 'jpg', 'large_image_url']) ??
          _dig(json, <String>['images', 'jpg', 'image_url'])) as String?,
      rating: (json['score'] as num?)?.toDouble() ?? 0,
      genres: <String>[
        for (final dynamic genre in genreList)
          if (genre is Map<String, dynamic> && genre['name'] is String) genre['name'] as String,
      ],
      year: (json['year'] as int?) ?? (_dig(json, <String>['aired', 'prop', 'from', 'year']) as int?),
      episodeCount: json['episodes'] as int?,
      status: json['status'] as String?,
    );
  }

  /// Kitsu anime entry (JSON:API item with `id` and `attributes`).
  factory MediaModel.fromKitsu(Map<String, dynamic> item) {
    final Map<String, dynamic> attributes =
        item['attributes'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final Map<String, dynamic> titles =
        attributes['titles'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final List<Object?> names = <Object?>[
      titles['en'],
      titles['en_jp'],
      attributes['canonicalTitle'],
      titles['ja_jp'],
    ];
    final String title = _firstNonEmpty(names) ?? 'Untitled';
    final String? start = attributes['startDate'] as String?;
    final double? rating = double.tryParse('${attributes['averageRating']}');
    return MediaModel(
      source: MetadataSource.kitsu,
      type: MediaType.anime,
      sourceId: int.tryParse('${item['id']}') ?? 0,
      title: title,
      originalTitle: titles['ja_jp'] as String?,
      altTitles: _otherNames(names, title),
      overview: (attributes['synopsis'] as String?) ?? '',
      posterUrl: (_dig(attributes, <String>['posterImage', 'large']) ??
          _dig(attributes, <String>['posterImage', 'original'])) as String?,
      backdropUrl: (_dig(attributes, <String>['coverImage', 'large']) ??
          _dig(attributes, <String>['coverImage', 'original'])) as String?,
      rating: rating == null ? 0 : rating / 10,
      year: (start != null && start.length >= 4) ? int.tryParse(start.substring(0, 4)) : null,
      episodeCount: attributes['episodeCount'] as int?,
      status: _prettyStatus(attributes['status'] as String?),
    );
  }

  /// TVmaze show.
  factory MediaModel.fromTvmaze(Map<String, dynamic> json) {
    final String? premiered = json['premiered'] as String?;
    final List<dynamic> genreList = json['genres'] as List<dynamic>? ?? const <dynamic>[];
    return MediaModel(
      source: MetadataSource.tvmaze,
      type: MediaType.series,
      sourceId: json['id'] as int,
      title: (json['name'] as String?) ?? 'Untitled',
      overview: _stripHtml(json['summary'] as String?),
      posterUrl: (_dig(json, <String>['image', 'medium']) ?? _dig(json, <String>['image', 'original']))
          as String?,
      backdropUrl: _dig(json, <String>['image', 'original']) as String?,
      rating: ((_dig(json, <String>['rating', 'average']) as num?) ?? 0).toDouble(),
      genres: <String>[
        for (final dynamic genre in genreList)
          if (genre is String) genre,
      ],
      year: (premiered != null && premiered.length >= 4)
          ? int.tryParse(premiered.substring(0, 4))
          : null,
      status: json['status'] as String?,
    );
  }

  final MetadataSource source;
  final MediaType type;
  final int sourceId;
  final String title;
  final String? originalTitle;

  /// Other names of the same title (original, romaji, english...), used to search BDIX servers.
  final List<String> altTitles;
  final String overview;
  final String? posterUrl;
  final String? backdropUrl;

  /// Score on a 0-10 scale (0 when unknown).
  final double rating;
  final List<String> genres;
  final int? year;
  final int? episodeCount;
  final String? status;

  /// Selected episode coordinates for a TV/anime provider request.
  final int? seasonNumber;
  final int? episodeNumber;

  /// Unique across metadata sources, e.g. `tmdb:movie:603`.
  String get uid => '${source.name}:${type.name}:$sourceId';

  MediaRef get ref => (source: source, type: type, id: sourceId);

  MediaModel copyWith({
    MetadataSource? source,
    MediaType? type,
    int? sourceId,
    String? title,
    String? originalTitle,
    List<String>? altTitles,
    String? overview,
    String? posterUrl,
    String? backdropUrl,
    double? rating,
    List<String>? genres,
    int? year,
    int? episodeCount,
    String? status,
    int? seasonNumber,
    int? episodeNumber,
  }) {
    return MediaModel(
      source: source ?? this.source,
      type: type ?? this.type,
      sourceId: sourceId ?? this.sourceId,
      title: title ?? this.title,
      originalTitle: originalTitle ?? this.originalTitle,
      altTitles: altTitles ?? this.altTitles,
      overview: overview ?? this.overview,
      posterUrl: posterUrl ?? this.posterUrl,
      backdropUrl: backdropUrl ?? this.backdropUrl,
      rating: rating ?? this.rating,
      genres: genres ?? this.genres,
      year: year ?? this.year,
      episodeCount: episodeCount ?? this.episodeCount,
      status: status ?? this.status,
      seasonNumber: seasonNumber ?? this.seasonNumber,
      episodeNumber: episodeNumber ?? this.episodeNumber,
    );
  }
}

String? _firstNonEmpty(List<Object?> values) {
  for (final Object? value in values) {
    if (value is String && value.isNotEmpty) {
      return value;
    }
  }
  return null;
}

String _stripHtml(String? input) {
  if (input == null) {
    return '';
  }
  return input
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .trim();
}

String? _prettyStatus(String? raw) {
  if (raw == null || raw.isEmpty) {
    return null;
  }
  final String lower = raw.toLowerCase().replaceAll('_', ' ');
  return '${lower[0].toUpperCase()}${lower.substring(1)}';
}

/// Reads a nested value, e.g. `_dig(json, ['images', 'jpg', 'image_url'])`. Null when missing.
Object? _dig(Object? source, List<String> path) {
  Object? current = source;
  for (final String key in path) {
    if (current is Map<String, dynamic>) {
      current = current[key];
    } else {
      return null;
    }
  }
  return current;
}

/// All distinct non-empty names except [main].
List<String> _otherNames(List<Object?> names, String main) {
  return <String>{
    for (final Object? name in names)
      if (name is String && name.isNotEmpty && name != main) name,
  }.toList();
}
