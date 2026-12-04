import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';

/// Finds the TMDB record of an anime from AniList, Jikan or Kitsu, so the embedded servers
/// (which only know TMDB ids) can play it.
///
/// It searches TMDB by title, takes the best title match, and reads the season from the title
/// ("Season 2", "2nd Season"). Episode numbers are passed on unchanged, so a show whose TMDB
/// seasons number episodes differently from the anime entry can open the wrong episode. The
/// result is remembered, so every server of one title shares a single lookup.
class TmdbAnimeMapper {
  TmdbAnimeMapper({required this.tmdb});

  final TmdbService tmdb;

  final Map<String, Future<MediaModel?>> _cache = <String, Future<MediaModel?>>{};

  /// True for anime records that have no TMDB id.
  static bool needsMapping(MediaModel media) =>
      media.type == MediaType.anime && media.source != MetadataSource.tmdb;

  /// The same title as a TMDB movie or series (with the season and episode set), or null when
  /// TMDB has no good match.
  Future<MediaModel?> map(MediaModel anime) {
    final String key = '${anime.source.name}:${anime.sourceId}';
    return _cache.putIfAbsent(key, () => _lookup(anime));
  }

  Future<MediaModel?> _lookup(MediaModel anime) async {
    final List<String> titles = <String>[
      baseTitle(anime.title),
      ...anime.altTitles,
    ].map(_stripSeason).where((String t) => t.trim().isNotEmpty).toList();
    final bool maybeMovie = anime.episodeCount == 1;

    for (final String query in titles.take(3)) {
      if (maybeMovie) {
        final MediaModel? movie = _best(await tmdb.searchMovies(query), titles);
        if (movie != null) {
          return MediaModel(
            source: MetadataSource.tmdb,
            type: MediaType.movie,
            sourceId: movie.sourceId,
            title: baseTitle(anime.title),
          );
        }
      }
      final MediaModel? series = _best(await tmdb.searchSeries(query), titles);
      if (series != null) {
        return MediaModel(
          source: MetadataSource.tmdb,
          type: MediaType.series,
          sourceId: series.sourceId,
          title: baseTitle(anime.title),
          seasonNumber: await _season(series.sourceId, anime),
          episodeNumber: anime.episodeNumber ?? 1,
        );
      }
    }
    return null;
  }

  /// The season to open: the number in the anime's title when TMDB has that season, else 1.
  Future<int> _season(int tvId, MediaModel anime) async {
    int? wanted;
    for (final String name in <String>[baseTitle(anime.title), ...anime.altTitles]) {
      wanted = seasonFromTitle(name);
      if (wanted != null) {
        break;
      }
    }
    if (wanted == null || wanted <= 1) {
      return 1;
    }
    final int target = wanted;
    try {
      final List<TmdbSeason> seasons = await tmdb.seasons(tvId);
      if (seasons.any((TmdbSeason s) => s.seasonNumber == target)) {
        return target;
      }
    } catch (_) {
      // Fall back to the first season.
    }
    return 1;
  }

  /// The best TMDB result for [titles]: an exact title match first, then a title that contains
  /// one of them. Null when nothing looks like the same show.
  static MediaModel? _best(List<MediaModel> results, List<String> titles) {
    final Set<String> wanted = <String>{for (final String t in titles) normalizeTitle(t)}
      ..remove('');
    MediaModel? contained;
    for (final MediaModel result in results.take(6)) {
      final List<String> names = <String>[
        result.title,
        if (result.originalTitle != null) result.originalTitle!,
      ].map(normalizeTitle).toList();
      if (names.any(wanted.contains)) {
        return result;
      }
      if (contained == null &&
          names.any((String n) => n.length >= 4 && wanted.any((String w) => w.contains(n) || n.contains(w)))) {
        contained = result;
      }
    }
    return contained;
  }

  /// Lower case letters and digits only, so punctuation and spacing do not matter.
  static String normalizeTitle(String title) =>
      title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0080-\uffff]'), '');

  static final RegExp _seasonWords = RegExp(
    r'\b(?:season\s*(\d+)|(\d+)(?:st|nd|rd|th)\s+season|\bs(\d+)\b)',
    caseSensitive: false,
  );

  /// The season number written in an anime title, or null.
  static int? seasonFromTitle(String title) {
    final RegExpMatch? match = _seasonWords.firstMatch(title);
    if (match == null) {
      return null;
    }
    for (int group = 1; group <= 3; group++) {
      final String? digits = match.group(group);
      if (digits != null) {
        return int.tryParse(digits);
      }
    }
    return null;
  }

  /// A title without its season words, which TMDB does not have in the show name.
  static String _stripSeason(String title) =>
      title.replaceAll(_seasonWords, '').replaceAll(RegExp(r'\s+'), ' ').trim();
}
