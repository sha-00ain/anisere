import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/jikan_service.dart';
import 'package:anisere/features/media/data/kitsu_service.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/data/tvmaze_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';

/// Single entry point for metadata. Routes each request to the right API and falls back to
/// the next API when one fails:
/// - anime: AniList, then Jikan, then Kitsu
/// - series: TMDB, then TVmaze (so series still work without a TMDB key)
/// - movies: TMDB
class MediaRepository {
  const MediaRepository({
    required this.tmdb,
    required this.anilist,
    required this.jikan,
    required this.kitsu,
    required this.tvmaze,
  });

  final TmdbService tmdb;
  final AniListService anilist;
  final JikanService jikan;
  final KitsuService kitsu;
  final TvmazeService tvmaze;

  /// Runs the attempts in order and returns the first result. When all fail, the first error
  /// is thrown (it is usually the most useful one, e.g. "TMDB API key is missing").
  Future<T> _firstSuccess<T>(List<Future<T> Function()> attempts) async {
    Object? firstError;
    StackTrace? firstStack;
    for (final Future<T> Function() attempt in attempts) {
      try {
        return await attempt();
      } catch (error, stack) {
        firstError ??= error;
        firstStack ??= stack;
      }
    }
    Error.throwWithStackTrace(firstError!, firstStack!);
  }

  Future<List<MediaModel>> trendingAnime() => _firstSuccess<List<MediaModel>>(
        <Future<List<MediaModel>> Function()>[
          () => anilist.trendingAnime(),
          () => jikan.trendingAnime(),
          () => kitsu.trendingAnime(),
        ],
      );

  Future<List<MediaModel>> popularAnime() => _firstSuccess<List<MediaModel>>(
        <Future<List<MediaModel>> Function()>[
          () => anilist.popularAnime(),
          () => jikan.trendingAnime(),
        ],
      );

  Future<List<MediaModel>> seasonalAnime({String? season, int? year}) =>
      anilist.seasonalAnime(season: season, year: year);

  Future<List<MediaModel>> upcomingAnime() => anilist.upcomingAnime();

  Future<List<MediaModel>> animeByGenre(String genre) => anilist.animeByGenre(genre);

  Future<List<MediaModel>> trendingMovies() => tmdb.trendingMovies();

  Future<List<MediaModel>> popularSeries() => _firstSuccess<List<MediaModel>>(
        <Future<List<MediaModel>> Function()>[
          () => tmdb.popularSeries(),
          () => tvmaze.popularSeries(),
        ],
      );

  Future<List<MediaModel>> search(MediaType type, String query) {
    switch (type) {
      case MediaType.movie:
        return tmdb.searchMovies(query);
      case MediaType.series:
        return _firstSuccess<List<MediaModel>>(
          <Future<List<MediaModel>> Function()>[
            () => tmdb.searchSeries(query),
            () => tvmaze.searchSeries(query),
          ],
        );
      case MediaType.anime:
        return _firstSuccess<List<MediaModel>>(
          <Future<List<MediaModel>> Function()>[
            () => anilist.searchAnime(query),
            () => jikan.searchAnime(query),
            () => kitsu.searchAnime(query),
          ],
        );
    }
  }

  Future<MediaModel> details(MediaRef ref) {
    switch (ref.source) {
      case MetadataSource.tmdb:
        return tmdb.details(ref.type, ref.id);
      case MetadataSource.anilist:
        return anilist.details(ref.id);
      case MetadataSource.jikan:
        return jikan.details(ref.id);
      case MetadataSource.kitsu:
        return kitsu.details(ref.id);
      case MetadataSource.tvmaze:
        return tvmaze.details(ref.id);
    }
  }
}
