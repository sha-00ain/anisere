import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';

/// Single entry point for metadata. Routes each request to the right API.
class MediaRepository {
  const MediaRepository({required this.tmdb, required this.anilist});

  final TmdbService tmdb;
  final AniListService anilist;

  Future<List<MediaModel>> trendingAnime() => anilist.trendingAnime();

  Future<List<MediaModel>> trendingMovies() => tmdb.trendingMovies();

  Future<List<MediaModel>> popularSeries() => tmdb.popularSeries();

  Future<List<MediaModel>> search(MediaType type, String query) {
    switch (type) {
      case MediaType.movie:
        return tmdb.searchMovies(query);
      case MediaType.series:
        return tmdb.searchSeries(query);
      case MediaType.anime:
        return anilist.searchAnime(query);
    }
  }

  Future<MediaModel> details(MediaRef ref) {
    switch (ref.source) {
      case MetadataSource.tmdb:
        return tmdb.details(ref.type, ref.id);
      case MetadataSource.anilist:
        return anilist.details(ref.id);
    }
  }
}
