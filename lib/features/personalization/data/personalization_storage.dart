import 'dart:convert';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/personalization/domain/personalization_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PersonalizationService {
  static const String _prefsKey = 'user_preferences_v1';
  static const String _libraryKey = 'user_library_items_v1';

  UserPreferences? _cachedPreferences;
  Map<String, LibraryItem>? _cachedLibrary;

  Future<UserPreferences> getPreferences() async {
    if (_cachedPreferences != null) return _cachedPreferences!;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      _cachedPreferences = const UserPreferences();
      return _cachedPreferences!;
    }
    try {
      final Object? json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        _cachedPreferences = UserPreferences.fromJson(json);
        return _cachedPreferences!;
      }
    } catch (_) {}
    _cachedPreferences = const UserPreferences();
    return _cachedPreferences!;
  }

  Future<void> savePreferences(UserPreferences preferences) async {
    _cachedPreferences = preferences;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(preferences.toJson()));
  }

  Future<Map<String, LibraryItem>> _getLibrary() async {
    if (_cachedLibrary != null) return _cachedLibrary!;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_libraryKey);
    final Map<String, LibraryItem> map = <String, LibraryItem>{};
    if (raw == null || raw.isEmpty) {
      _cachedLibrary = map;
      return map;
    }
    try {
      final Object? json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        json.forEach((String key, dynamic value) {
          if (value is Map<String, dynamic>) {
            map[key] = LibraryItem.fromJson(value);
          }
        });
      }
    } catch (_) {}
    _cachedLibrary = map;
    return map;
  }

  Future<void> _persistLibrary(Map<String, LibraryItem> library) async {
    _cachedLibrary = library;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> raw = <String, dynamic>{
      for (final MapEntry<String, LibraryItem> e in library.entries) e.key: e.value.toJson(),
    };
    await prefs.setString(_libraryKey, jsonEncode(raw));
  }

  Future<void> recordProgress(MediaModel media, Duration position, Duration duration) async {
    final Map<String, LibraryItem> library = await _getLibrary();
    final bool completed = duration.inSeconds > 0 &&
        (position.inSeconds / duration.inSeconds >= 0.90 ||
            duration.inSeconds - position.inSeconds <= 20);

    final LibraryItem existing = library[media.uid] ??
        LibraryItem(
          media: media,
          status: completed ? WatchStatus.completed : WatchStatus.inProgress,
          lastWatchedAt: DateTime.now(),
        );

    library[media.uid] = LibraryItem(
      media: media,
      status: completed ? WatchStatus.completed : WatchStatus.inProgress,
      lastWatchedAt: DateTime.now(),
      positionMs: completed ? 0 : position.inMilliseconds,
      durationMs: duration.inMilliseconds,
      isFavorite: existing.isFavorite,
    );

    await _persistLibrary(library);
  }

  Future<void> toggleFavorite(MediaModel media) async {
    final Map<String, LibraryItem> library = await _getLibrary();
    final LibraryItem? existing = library[media.uid];
    if (existing != null) {
      library[media.uid] = LibraryItem(
        media: media,
        status: existing.status,
        lastWatchedAt: existing.lastWatchedAt,
        positionMs: existing.positionMs,
        durationMs: existing.durationMs,
        isFavorite: !existing.isFavorite,
      );
    } else {
      library[media.uid] = LibraryItem(
        media: media,
        status: WatchStatus.planToWatch,
        lastWatchedAt: DateTime.now(),
        isFavorite: true,
      );
    }
    await _persistLibrary(library);
  }

  Future<bool> isFavorite(String uid) async {
    final Map<String, LibraryItem> library = await _getLibrary();
    return library[uid]?.isFavorite ?? false;
  }

  Future<void> setWatchStatus(MediaModel media, WatchStatus status) async {
    final Map<String, LibraryItem> library = await _getLibrary();
    final LibraryItem? existing = library[media.uid];
    library[media.uid] = LibraryItem(
      media: media,
      status: status,
      lastWatchedAt: DateTime.now(),
      positionMs: existing?.positionMs ?? 0,
      durationMs: existing?.durationMs ?? 0,
      isFavorite: existing?.isFavorite ?? false,
    );
    await _persistLibrary(library);
  }

  Future<void> removeFromLibrary(String uid) async {
    final Map<String, LibraryItem> library = await _getLibrary();
    if (library.containsKey(uid)) {
      library.remove(uid);
      await _persistLibrary(library);
    }
  }

  Future<List<LibraryItem>> getContinueWatching() async {
    final Map<String, LibraryItem> library = await _getLibrary();
    final List<LibraryItem> inProgress = library.values
        .where((LibraryItem item) => item.status == WatchStatus.inProgress && item.positionMs > 5000)
        .toList()
      ..sort((LibraryItem a, LibraryItem b) => b.lastWatchedAt.compareTo(a.lastWatchedAt));
    return inProgress;
  }

  Future<List<LibraryItem>> getFavorites() async {
    final Map<String, LibraryItem> library = await _getLibrary();
    return library.values.where((LibraryItem item) => item.isFavorite).toList();
  }

  Future<List<LibraryItem>> getWatchlist() async {
    final Map<String, LibraryItem> library = await _getLibrary();
    return library.values
        .where((LibraryItem item) => item.status == WatchStatus.planToWatch || item.isFavorite)
        .toList();
  }

  Future<List<LibraryItem>> getWatchHistory() async {
    final Map<String, LibraryItem> library = await _getLibrary();
    final List<LibraryItem> history = library.values.toList()
      ..sort((LibraryItem a, LibraryItem b) => b.lastWatchedAt.compareTo(a.lastWatchedAt));
    return history;
  }

  /// Lightweight offline recommendations scoring:
  /// Scores candidates based on user's watched genres and ratings.
  List<MediaModel> recommendFromPool(List<MediaModel> candidates, List<LibraryItem> history) {
    if (history.isEmpty) return candidates;

    // Count favorite genres
    final Map<String, int> genreCounts = <String, int>{};
    for (final LibraryItem item in history) {
      for (final String genre in item.media.genres) {
        genreCounts[genre] = (genreCounts[genre] ?? 0) + 1;
      }
    }

    final Set<String> watchedIds = history.map((LibraryItem item) => item.media.uid).toSet();
    final List<({MediaModel media, double score})> scored = <({MediaModel media, double score})>[];

    for (final MediaModel candidate in candidates) {
      if (watchedIds.contains(candidate.uid)) continue;
      double score = candidate.rating;
      for (final String genre in candidate.genres) {
        if (genreCounts.containsKey(genre)) {
          score += (genreCounts[genre]! * 1.5);
        }
      }
      scored.add((media: candidate, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.media).toList();
  }
}
