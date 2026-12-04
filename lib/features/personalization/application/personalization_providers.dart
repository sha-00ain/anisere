import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/personalization/data/personalization_storage.dart';
import 'package:anisere/features/personalization/domain/personalization_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final personalizationServiceProvider = Provider<PersonalizationService>((Ref ref) {
  return PersonalizationService();
});

final userPreferencesProvider = FutureProvider<UserPreferences>((Ref ref) async {
  return ref.watch(personalizationServiceProvider).getPreferences();
});

final continueWatchingProvider = FutureProvider<List<LibraryItem>>((Ref ref) async {
  return ref.watch(personalizationServiceProvider).getContinueWatching();
});

final favoritesProvider = FutureProvider<List<LibraryItem>>((Ref ref) async {
  return ref.watch(personalizationServiceProvider).getFavorites();
});

final watchlistProvider = FutureProvider<List<LibraryItem>>((Ref ref) async {
  return ref.watch(personalizationServiceProvider).getWatchlist();
});

final watchHistoryProvider = FutureProvider<List<LibraryItem>>((Ref ref) async {
  return ref.watch(personalizationServiceProvider).getWatchHistory();
});

final isFavoriteProvider = FutureProvider.family<bool, String>((Ref ref, String uid) async {
  return ref.watch(personalizationServiceProvider).isFavorite(uid);
});

final recommendationsProvider = FutureProvider<List<MediaModel>>((Ref ref) async {
  final PersonalizationService service = ref.watch(personalizationServiceProvider);
  final List<LibraryItem> history = await service.getWatchHistory();

  // Combine trending anime, trending movies, and popular series as discovery pool
  final List<MediaModel> movies = await ref.watch(trendingMoviesProvider.future).catchError((_) => <MediaModel>[]);
  final List<MediaModel> anime = await ref.watch(trendingAnimeProvider.future).catchError((_) => <MediaModel>[]);
  final List<MediaModel> series = await ref.watch(popularSeriesProvider.future).catchError((_) => <MediaModel>[]);

  final List<MediaModel> pool = <MediaModel>[...movies, ...anime, ...series];
  return service.recommendFromPool(pool, history);
});
