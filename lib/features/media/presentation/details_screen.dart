import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/bdix/presentation/bdix_sources_sheet.dart';
import 'package:anisere/features/bdix/presentation/bdix_prefetch_on_open.dart';
import 'package:anisere/features/downloads/presentation/download_options_sheet.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:anisere/features/player/presentation/stream_picker_sheet.dart';
import 'package:anisere/features/sources/application/source_session_cache.dart';
import 'package:anisere/features/sources/presentation/source_player_screen.dart';
import 'package:anisere/features/personalization/application/personalization_providers.dart';
import 'package:anisere/features/torrent/presentation/add_torrent_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void openDetails(BuildContext context, MediaModel media) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext routeContext) => DetailsScreen(media: media),
    ),
  );
}

class DetailsScreen extends ConsumerWidget {
  const DetailsScreen({super.key, required this.media});

  /// Summary from the list screen. Shown immediately while full details load.
  final MediaModel media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<MediaModel> detailsAsync = ref.watch(mediaDetailsProvider(media.ref));
    final MediaModel shown = detailsAsync.maybeWhen(
      data: (MediaModel details) => details,
      orElse: () => media,
    );

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          // Starts choosing and loading the source in the background, so Watch opens at once.
          SliverToBoxAdapter(child: _PrewarmSources(media: shown)),
          SliverAppBar(
            pinned: true,
            expandedHeight: 260,
            backgroundColor: AppColors.background,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  NetworkPoster(url: shown.backdropUrl ?? shown.posterUrl),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[Color(0x66000000), AppColors.background],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  BdixPrefetchOnOpen(media: media),
                  Text(
                    shown.title,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  _MetaRow(media: shown),
                  if (shown.genres.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final String genre in shown.genres) Chip(label: Text(genre)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text(
                    'Overview',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    shown.overview.isEmpty ? 'No overview available.' : shown.overview,
                    style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
                  ),
                  if (detailsAsync.isLoading) ...<Widget>[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                  if (detailsAsync.hasError) ...<Widget>[
                    const SizedBox(height: 16),
                    Text(
                      'Could not load full details: ${describeError(detailsAsync.error!)}',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                  const SizedBox(height: 24),
                  const Text(
                    'Watch',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: () => openSourcePlayer(context, shown),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Watch'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showStreamPicker(context, shown),
                        icon: const Icon(Icons.link),
                        label: const Text('Play a link'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showBdixSources(context, shown),
                        icon: const Icon(Icons.dns_outlined),
                        label: const Text('BDIX server'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showAddTorrentSheet(context, media: shown),
                        icon: const Icon(Icons.downloading),
                        label: const Text('Torrent'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showDownloadOptionsSheet(context, shown),
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Download'),
                      ),
                      Consumer(
                        builder: (BuildContext ctx, WidgetRef ref, _) {
                          final isFav = ref.watch(isFavoriteProvider(shown.uid)).value ?? false;
                          return OutlinedButton.icon(
                            onPressed: () async {
                              await ref.read(personalizationServiceProvider).toggleFavorite(shown);
                              ref.invalidate(isFavoriteProvider(shown.uid));
                              ref.invalidate(favoritesProvider);
                              ref.invalidate(watchlistProvider);
                            },
                            icon: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                                color: isFav ? Colors.redAccent : null),
                            label: Text(isFav ? 'Favorited' : 'Favorite'),
                          );
                        },
                      ),
                    ],
                  ),
                  if (shown.type == MediaType.series && shown.source == MetadataSource.tmdb) ...<Widget>[
                    const SizedBox(height: 24),
                    const Text('Episodes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    _TmdbSeasonList(media: shown),
                  ],
                  if (shown.type == MediaType.anime) ...<Widget>[
                    const SizedBox(height: 24),
                    const Text('Episodes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    _AnimeEpisodeList(media: shown),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.media});

  final MediaModel media;

  @override
  Widget build(BuildContext context) {
    const TextStyle style = TextStyle(color: AppColors.textSecondary);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (media.rating > 0)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
              const SizedBox(width: 4),
              Text(media.rating.toStringAsFixed(1), style: style),
            ],
          ),
        if (media.year != null) Text('${media.year}', style: style),
        Text(media.type.label, style: style),
        if (media.episodeCount != null) Text('${media.episodeCount} episodes', style: style),
        if (media.status != null) Text(media.status!, style: style),
      ],
    );
  }
}


class _TmdbSeasonList extends ConsumerWidget {
  const _TmdbSeasonList({required this.media});
  final MediaModel media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seasons = ref.watch(tmdbSeasonsProvider(media.sourceId));
    return seasons.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace stack) => Text('Episode list unavailable: $error'),
      data: (List<TmdbSeason> values) => Column(children: <Widget>[
        for (final season in values.where((TmdbSeason item) => item.seasonNumber >= 0))
          _SeasonExpansion(media: media, season: season),
      ]),
    );
  }
}

class _AnimeEpisodeList extends StatelessWidget {
  const _AnimeEpisodeList({required this.media});
  final MediaModel media;

  @override
  Widget build(BuildContext context) {
    final int count = media.episodeCount ?? 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Available: $count episodes', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (int ep = 1; ep <= count.clamp(1, 100); ep++)
              ActionChip(
                avatar: const Icon(Icons.play_arrow, size: 16),
                label: Text('EP $ep'),
                onPressed: () {
                  final MediaModel selected = media.copyWith(
                    title: '${media.title} Episode $ep',
                    episodeNumber: ep,
                  );
                  openSourcePlayer(context, selected);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _SeasonExpansion extends ConsumerWidget {
  const _SeasonExpansion({required this.media, required this.season});
  final MediaModel media;
  final TmdbSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final episodes = ref.watch(tmdbEpisodesProvider((tvId: media.sourceId, season: season.seasonNumber)));
    return ExpansionTile(
      title: Text(season.name),
      subtitle: Text('${season.episodeCount} episodes'),
      children: <Widget>[
        episodes.when(
          loading: () => const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
          error: (Object error, StackTrace stack) => ListTile(title: Text('Could not load episodes: $error')),
          data: (List<TmdbEpisode> items) => Column(children: <Widget>[
            for (final episode in items)
              ListTile(
                leading: SizedBox(width: 88, child: episode.stillUrl == null
                    ? const Center(child: Icon(Icons.play_circle_outline))
                    : Image.network(episode.stillUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.movie))),
                title: Text('E${episode.episodeNumber.toString().padLeft(2, '0')} · ${episode.name}'),
                subtitle: Text(episode.overview, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.play_arrow),
                onTap: () {
                  final String ep = 'S${season.seasonNumber.toString().padLeft(2, '0')}E${episode.episodeNumber.toString().padLeft(2, '0')}';
                  final MediaModel selected = MediaModel(
                    source: media.source, type: media.type, sourceId: media.sourceId,
                    title: '${media.title} $ep - ${episode.name}', originalTitle: media.originalTitle,
                    altTitles: media.altTitles, overview: episode.overview, posterUrl: media.posterUrl,
                    backdropUrl: episode.stillUrl ?? media.backdropUrl, rating: media.rating,
                    genres: media.genres, year: media.year, episodeCount: media.episodeCount, status: media.status,
                  );
                  openSourcePlayer(context, selected);
                },
              ),
          ]),
        ),
      ],
    );
  }
}


/// Zero-size widget that starts the sources of a title in the background when its details open.
class _PrewarmSources extends ConsumerStatefulWidget {
  const _PrewarmSources({required this.media});

  final MediaModel media;

  @override
  ConsumerState<_PrewarmSources> createState() => _PrewarmSourcesState();
}

class _PrewarmSourcesState extends ConsumerState<_PrewarmSources> {
  @override
  void initState() {
    super.initState();
    ref.read(sourceSessionCacheProvider).prewarm(widget.media);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
