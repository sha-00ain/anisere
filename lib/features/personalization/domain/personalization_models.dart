import 'package:anisere/features/media/domain/media_model.dart';

enum WatchStatus { inProgress, completed, planToWatch, dropped }

/// User configuration settings for playback, streaming, and content preferences.
class UserPreferences {
  const UserPreferences({
    this.preferredQuality = 'auto',
    this.preferredAudioLanguage = 'auto',
    this.preferredSubtitleLanguage = 'en',
    this.autoPlayNext = true,
    this.enableHardwareAcceleration = true,
    this.defaultPlaybackSpeed = 1.0,
    this.favoriteGenres = const <String>[],
  });

  final String preferredQuality;
  final String preferredAudioLanguage;
  final String preferredSubtitleLanguage;
  final bool autoPlayNext;
  final bool enableHardwareAcceleration;
  final double defaultPlaybackSpeed;
  final List<String> favoriteGenres;

  UserPreferences copyWith({
    String? preferredQuality,
    String? preferredAudioLanguage,
    String? preferredSubtitleLanguage,
    bool? autoPlayNext,
    bool? enableHardwareAcceleration,
    double? defaultPlaybackSpeed,
    List<String>? favoriteGenres,
  }) {
    return UserPreferences(
      preferredQuality: preferredQuality ?? this.preferredQuality,
      preferredAudioLanguage: preferredAudioLanguage ?? this.preferredAudioLanguage,
      preferredSubtitleLanguage: preferredSubtitleLanguage ?? this.preferredSubtitleLanguage,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      enableHardwareAcceleration: enableHardwareAcceleration ?? this.enableHardwareAcceleration,
      defaultPlaybackSpeed: defaultPlaybackSpeed ?? this.defaultPlaybackSpeed,
      favoriteGenres: favoriteGenres ?? this.favoriteGenres,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'preferredQuality': preferredQuality,
        'preferredAudioLanguage': preferredAudioLanguage,
        'preferredSubtitleLanguage': preferredSubtitleLanguage,
        'autoPlayNext': autoPlayNext,
        'enableHardwareAcceleration': enableHardwareAcceleration,
        'defaultPlaybackSpeed': defaultPlaybackSpeed,
        'favoriteGenres': favoriteGenres,
      };

  factory UserPreferences.fromJson(Map<String, dynamic> json) => UserPreferences(
        preferredQuality: json['preferredQuality'] as String? ?? 'auto',
        preferredAudioLanguage: json['preferredAudioLanguage'] as String? ?? 'auto',
        preferredSubtitleLanguage: json['preferredSubtitleLanguage'] as String? ?? 'en',
        autoPlayNext: json['autoPlayNext'] as bool? ?? true,
        enableHardwareAcceleration: json['enableHardwareAcceleration'] as bool? ?? true,
        defaultPlaybackSpeed: (json['defaultPlaybackSpeed'] as num?)?.toDouble() ?? 1.0,
        favoriteGenres: (json['favoriteGenres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
            const <String>[],
      );
}

/// An entry in the user's personal media library (Favorites, Watchlist, History).
class LibraryItem {
  const LibraryItem({
    required this.media,
    required this.status,
    required this.lastWatchedAt,
    this.positionMs = 0,
    this.durationMs = 0,
    this.isFavorite = false,
  });

  final MediaModel media;
  final WatchStatus status;
  final DateTime lastWatchedAt;
  final int positionMs;
  final int durationMs;
  final bool isFavorite;

  double get progress => durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'source': media.source.name,
        'type': media.type.name,
        'sourceId': media.sourceId,
        'title': media.title,
        'originalTitle': media.originalTitle,
        'altTitles': media.altTitles,
        'overview': media.overview,
        'posterUrl': media.posterUrl,
        'backdropUrl': media.backdropUrl,
        'rating': media.rating,
        'genres': media.genres,
        'year': media.year,
        'episodeCount': media.episodeCount,
        'status': media.status,
        'seasonNumber': media.seasonNumber,
        'episodeNumber': media.episodeNumber,
        'watchStatus': status.name,
        'lastWatchedAt': lastWatchedAt.toIso8601String(),
        'positionMs': positionMs,
        'durationMs': durationMs,
        'isFavorite': isFavorite,
      };

  factory LibraryItem.fromJson(Map<String, dynamic> json) {
    final MetadataSource source = MetadataSource.values.firstWhere(
      (MetadataSource s) => s.name == json['source'],
      orElse: () => MetadataSource.tmdb,
    );
    final MediaType type = MediaType.values.firstWhere(
      (MediaType t) => t.name == json['type'],
      orElse: () => MediaType.movie,
    );
    final WatchStatus watchStatus = WatchStatus.values.firstWhere(
      (WatchStatus ws) => ws.name == json['watchStatus'],
      orElse: () => WatchStatus.inProgress,
    );

    final MediaModel media = MediaModel(
      source: source,
      type: type,
      sourceId: json['sourceId'] as int? ?? 0,
      title: json['title'] as String? ?? 'Untitled',
      originalTitle: json['originalTitle'] as String?,
      altTitles: (json['altTitles'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const <String>[],
      overview: json['overview'] as String? ?? '',
      posterUrl: json['posterUrl'] as String?,
      backdropUrl: json['backdropUrl'] as String?,
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      genres: (json['genres'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const <String>[],
      year: json['year'] as int?,
      episodeCount: json['episodeCount'] as int?,
      status: json['status'] as String?,
      seasonNumber: json['seasonNumber'] as int?,
      episodeNumber: json['episodeNumber'] as int?,
    );

    return LibraryItem(
      media: media,
      status: watchStatus,
      lastWatchedAt: DateTime.tryParse(json['lastWatchedAt'] as String? ?? '') ?? DateTime.now(),
      positionMs: json['positionMs'] as int? ?? 0,
      durationMs: json['durationMs'] as int? ?? 0,
      isFavorite: json['isFavorite'] as bool? ?? false,
    );
  }
}
