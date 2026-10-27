import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/bdix/presentation/bdix_sources_sheet.dart';
import 'package:anisere/features/bdix/presentation/bdix_prefetch_on_open.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:anisere/features/player/presentation/stream_picker_sheet.dart';
import 'package:anisere/features/sources/presentation/source_player_screen.dart';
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
                    ],
                  ),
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
