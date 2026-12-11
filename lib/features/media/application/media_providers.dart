import 'package:anisere/core/config/tmdb_key_store.dart';
import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/jikan_service.dart';
import 'package:anisere/features/media/data/kitsu_service.dart';
import 'package:anisere/features/media/data/media_repository.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/data/tvmaze_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

typedef SearchArgs = ({MediaType type, String query});

final Provider<http.Client> httpClientProvider = Provider<http.Client>((Ref ref) {
  final http.Client client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final Provider<TmdbService> tmdbServiceProvider = Provider<TmdbService>((Ref ref) {
  return TmdbService(
    client: ref.watch(httpClientProvider),
    apiKey: ref.watch(tmdbApiKeyProvider),
  );
});

final Provider<AniListService> anilistServiceProvider = Provider<AniListService>((Ref ref) {
  return AniListService(client: ref.watch(httpClientProvider));
});

final Provider<JikanService> jikanServiceProvider = Provider<JikanService>((Ref ref) {
  return JikanService(client: ref.watch(httpClientProvider));
});

final Provider<KitsuService> kitsuServiceProvider = Provider<KitsuService>((Ref ref) {
  return KitsuService(client: ref.watch(httpClientProvider));
});

final Provider<TvmazeService> tvmazeServiceProvider = Provider<TvmazeService>((Ref ref) {
  return TvmazeService(client: ref.watch(httpClientProvider));
});

final Provider<MediaRepository> mediaRepositoryProvider = Provider<MediaRepository>((Ref ref) {
  return MediaRepository(
    tmdb: ref.watch(tmdbServiceProvider),
    anilist: ref.watch(anilistServiceProvider),
    jikan: ref.watch(jikanServiceProvider),
    kitsu: ref.watch(kitsuServiceProvider),
    tvmaze: ref.watch(tvmazeServiceProvider),
  );
});

final FutureProvider<List<MediaModel>> trendingAnimeProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).trendingAnime();
});

final FutureProvider<List<MediaModel>> popularAnimeProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).popularAnime();
});

final FutureProvider<List<MediaModel>> seasonalAnimeProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).seasonalAnime();
});

final FutureProvider<List<MediaModel>> upcomingAnimeProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).upcomingAnime();
});

final animeByGenreProvider =
    FutureProvider.family<List<MediaModel>, String>((Ref ref, String genre) {
  return ref.watch(mediaRepositoryProvider).animeByGenre(genre);
});

final FutureProvider<List<MediaModel>> trendingMoviesProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).trendingMovies();
});

final FutureProvider<List<MediaModel>> popularSeriesProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(mediaRepositoryProvider).popularSeries();
});

final searchResultsProvider =
    FutureProvider.family<List<MediaModel>, SearchArgs>((Ref ref, SearchArgs args) {
  return ref.watch(mediaRepositoryProvider).search(args.type, args.query);
});

final mediaDetailsProvider =
    FutureProvider.family<MediaModel, MediaRef>((Ref ref, MediaRef mediaRef) {
  return ref.watch(mediaRepositoryProvider).details(mediaRef);
});


final FutureProvider<List<MediaModel>> dramaProvider = FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(tmdbServiceProvider).discoverDrama();
});

final dramaByCountryProvider =
    FutureProvider.family<List<MediaModel>, String?>((Ref ref, String? country) {
  return ref.watch(tmdbServiceProvider).discoverDrama(country: country);
});

final tmdbSeasonsProvider =
    FutureProvider.family<List<TmdbSeason>, int>((Ref ref, int tvId) {
  return ref.watch(tmdbServiceProvider).seasons(tvId);
});

final tmdbEpisodesProvider =
    FutureProvider.family<List<TmdbEpisode>, ({int tvId, int season})>((Ref ref, ({int tvId, int season}) args) {
  return ref.watch(tmdbServiceProvider).episodes(args.tvId, args.season);
});

final FutureProvider<List<MediaModel>> popularMoviesProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(tmdbServiceProvider).popularMovies();
});

final FutureProvider<List<MediaModel>> topRatedMoviesProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(tmdbServiceProvider).topRatedMovies();
});

final FutureProvider<List<MediaModel>> topRatedSeriesProvider =
    FutureProvider<List<MediaModel>>((Ref ref) {
  return ref.watch(tmdbServiceProvider).topRatedSeries();
});

/// Titles for the big banner at the top of Home: the best of anime, movies and series that have
/// a wide picture. A source that fails (no TMDB key, no network) is skipped.
final FutureProvider<List<MediaModel>> heroItemsProvider =
    FutureProvider<List<MediaModel>>((Ref ref) async {
  Future<List<MediaModel>> safe(Future<List<MediaModel>> future) =>
      future.catchError((Object error) => <MediaModel>[]);
  final List<List<MediaModel>> groups = await Future.wait(<Future<List<MediaModel>>>[
    safe(ref.watch(trendingAnimeProvider.future)),
    safe(ref.watch(trendingMoviesProvider.future)),
    safe(ref.watch(popularSeriesProvider.future)),
  ]);
  final List<MediaModel> picked = <MediaModel>[];
  for (int round = 0; round < 4; round++) {
    for (final List<MediaModel> group in groups) {
      final List<MediaModel> withArt =
          group.where((MediaModel m) => m.backdropUrl != null).toList();
      if (round < withArt.length) {
        picked.add(withArt[round]);
      }
    }
  }
  return picked.take(8).toList();
});

/// The seasons, movies, OVAs and side stories of an anime, oldest first.
final animeFranchiseProvider =
    FutureProvider.family<List<AnimeEntry>, int>((Ref ref, int id) {
  return ref.watch(anilistServiceProvider).franchise(id);
});
