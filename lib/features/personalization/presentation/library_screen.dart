import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/widgets/empty_state.dart';
import 'package:anisere/core/widgets/loading_indicator.dart';
import 'package:anisere/features/downloads/presentation/downloads_screen.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:anisere/features/personalization/application/personalization_providers.dart';
import 'package:anisere/features/personalization/domain/personalization_models.dart';
import 'package:anisere/features/sources/presentation/source_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Library', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: <Widget>[
          IconButton(
            tooltip: 'Offline Downloads',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const DownloadsScreen(initialTabIndex: 1),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accent,
          isScrollable: true,
          tabs: const <Widget>[
            Tab(text: 'Continue Watching'),
            Tab(text: 'Watchlist'),
            Tab(text: 'Favorites'),
            Tab(text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: <Widget>[
          _ContinueWatchingTab(),
          _MediaListTab(provider: watchlistProvider, emptyTitle: 'Your Watchlist is empty'),
          _MediaListTab(provider: favoritesProvider, emptyTitle: 'No favorites added yet'),
          _MediaListTab(provider: watchHistoryProvider, emptyTitle: 'No watch history yet'),
        ],
      ),
    );
  }
}

class _ContinueWatchingTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LibraryItem>> asyncItems = ref.watch(continueWatchingProvider);

    return asyncItems.when(
      loading: () => const Center(child: AppLoadingIndicator()),
      error: (e, _) => Center(child: Text('Failed to load: $e')),
      data: (List<LibraryItem> items) {
        if (items.isEmpty) {
          return const AppEmptyState(
            icon: Icons.play_circle_outline,
            title: 'Nothing in progress',
            message: 'Content you start watching will appear here so you can pick up where you left off.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (BuildContext context, int index) {
            final LibraryItem item = items[index];
            final MediaModel media = item.media;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openSourcePlayer(context, media),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 70,
                        height: 95,
                        child: NetworkPoster(url: media.posterUrl),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            media.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            media.type.label,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: item.progress,
                              minHeight: 5,
                              backgroundColor: Colors.white12,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accent),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${(item.progress * 100).round()}% watched',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.play_circle_fill, size: 36, color: AppColors.accent),
                      onPressed: () => openSourcePlayer(context, media),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _MediaListTab extends ConsumerWidget {
  const _MediaListTab({required this.provider, required this.emptyTitle});

  final FutureProvider<List<LibraryItem>> provider;
  final String emptyTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LibraryItem>> asyncItems = ref.watch(provider);

    return asyncItems.when(
      loading: () => const Center(child: AppLoadingIndicator()),
      error: (e, _) => Center(child: Text('Failed to load: $e')),
      data: (List<LibraryItem> items) {
        if (items.isEmpty) {
          return AppEmptyState(
            icon: Icons.movie_filter_outlined,
            title: emptyTitle,
            message: 'Browse movies, anime, or TV series and add them to your library.',
          );
        }

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 0.62,
            crossAxisSpacing: 10,
            mainAxisSpacing: 12,
          ),
          itemCount: items.length,
          itemBuilder: (BuildContext context, int index) {
            final MediaModel media = items[index].media;
            return GestureDetector(
              onTap: () => openDetails(context, media),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: NetworkPoster(url: media.posterUrl),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    media.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
