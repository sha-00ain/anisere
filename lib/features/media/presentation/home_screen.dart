import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/media_section.dart';
import 'package:anisere/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AniSere',
          style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (BuildContext routeContext) => const SettingsScreen(),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        children: <Widget>[
          MediaSection(
            title: 'Trending Anime',
            items: ref.watch(trendingAnimeProvider),
            onRetry: () => ref.invalidate(trendingAnimeProvider),
            onTap: (MediaModel media) => openDetails(context, media),
          ),
          MediaSection(
            title: 'Trending Movies',
            items: ref.watch(trendingMoviesProvider),
            onRetry: () => ref.invalidate(trendingMoviesProvider),
            onTap: (MediaModel media) => openDetails(context, media),
          ),
          MediaSection(
            title: 'Popular Series',
            items: ref.watch(popularSeriesProvider),
            onRetry: () => ref.invalidate(popularSeriesProvider),
            onTap: (MediaModel media) => openDetails(context, media),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
