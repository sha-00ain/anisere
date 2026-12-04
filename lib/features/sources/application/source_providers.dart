import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/embed_navigation.dart';
import 'package:anisere/features/sources/application/unified_provider_engine.dart';
import 'package:anisere/features/sources/data/bdix_source.dart';
import 'package:anisere/features/sources/data/embed_catalog_sources.dart';
import 'package:anisere/features/sources/data/extra_embed_sources.dart';
import 'package:anisere/features/sources/data/web_site_sources.dart';
import 'package:anisere/features/sources/data/hindilinks4u_source.dart';
import 'package:anisere/features/sources/data/primary_source_store.dart';
import 'package:anisere/features/sources/data/template_source.dart';
import 'package:anisere/features/sources/data/tmdb_anime_mapper.dart';
import 'package:anisere/features/sources/data/tmdb_mapped_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Remembers the source that worked last (see [PrimarySourceStore]).
final Provider<PrimarySourceStore> primarySourceStoreProvider =
    Provider<PrimarySourceStore>((Ref ref) => const PrimarySourceStore());

/// THE SOURCE REGISTRY. Every source the player can use is listed here.
/// To add a source, write a `SourceProvider` and add one line to the list below
/// (see docs/ADDING_SOURCES.md). Sources from `assets/custom_sources.json` are added too.
final FutureProvider<List<SourceProvider>> sourceProvidersProvider =
    FutureProvider<List<SourceProvider>>((Ref ref) async {
  final http.Client client = ref.watch(httpClientProvider);
  final List<SourceProvider> custom = await loadCustomSources(client);
  // Embedded provider pages need a WebView, which this app has on Android, iOS and macOS only.
  final bool embeds = embedPlaybackSupported;
  // Anime from AniList/Jikan/Kitsu have no TMDB id: the mapper finds it by title.
  final TmdbAnimeMapper mapper = TmdbAnimeMapper(tmdb: ref.read(tmdbServiceProvider));
  SourceProvider mapped(SourceProvider inner) => TmdbMappedSource(inner: inner, mapper: mapper);
  return <SourceProvider>[
    // Instant sources first (an address built from the TMDB id, no search). They are the
    // quickest way to start playing, in the order the reference app tries them.
    if (embeds) mapped(const VidFastSourceProvider()),
    if (embeds) mapped(const VidLinkSourceProvider()),
    if (embeds) mapped(const VidSrcSourceProvider()),
    if (embeds) const VidNestSourceProvider(), // knows AniList ids itself
    if (embeds) mapped(const VixsrcSourceProvider()),
    if (embeds) for (final TmdbPatternEmbedSource extra in extraEmbedSources) mapped(extra),
    // Websites the user browses by hand (never opened automatically).
    if (embeds) ...webSiteSources,
    // Sources that search a server (slower, so they come after the instant ones).
    HindiLinks4uSourceProvider(client: client),
    BdixSourceProvider(route: (MediaModel media) => ref.read(bdixPrefetcherProvider).route(media)),
    // <- add your own SourceProvider here
    ...custom,
  ];
});

final FutureProvider<UnifiedProviderEngine> unifiedProviderEngineProvider =
    FutureProvider<UnifiedProviderEngine>((Ref ref) async {
  final List<SourceProvider> providers = await ref.watch(sourceProvidersProvider.future);
  return UnifiedProviderEngine(providers: providers);
});
