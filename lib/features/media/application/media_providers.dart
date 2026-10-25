import 'package:anisere/core/config/app_config.dart';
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
    apiKey: AppConfig.tmdbApiKey,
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
