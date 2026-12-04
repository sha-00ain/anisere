import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/widgets/tmdb_key_dialog.dart';
import 'package:anisere/features/bdix/presentation/bdix_screen.dart';
import 'package:anisere/features/downloads/presentation/downloads_screen.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/continue_watching_row.dart';
import 'package:anisere/features/media/presentation/widgets/hero_carousel.dart';
import 'package:anisere/features/media/presentation/widgets/media_section.dart';
import 'package:anisere/features/settings/presentation/settings_screen.dart';
import 'package:anisere/features/torrent/presentation/torrents_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One titled row of Home.
class _HomeRow {
  const _HomeRow(this.title, this.provider);

  final String title;
  final FutureProvider<List<MediaModel>> provider;
}

/// Home: the banner, "continue watching", then rows. Rows load when they scroll into view, so
/// opening the app does not fire a dozen requests at once.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static final List<_HomeRow> _rows = <_HomeRow>[
    _HomeRow('Trending Anime', trendingAnimeProvider),
    _HomeRow('Trending Movies', trendingMoviesProvider),
    _HomeRow('Popular Series', popularSeriesProvider),
    _HomeRow('Popular Anime', popularAnimeProvider),
    _HomeRow('K-Drama', _kDrama),
    _HomeRow('Airing This Season', seasonalAnimeProvider),
    _HomeRow('Popular Movies', popularMoviesProvider),
    _HomeRow('C-Drama', _cDrama),
    _HomeRow('Top Rated Series', topRatedSeriesProvider),
    _HomeRow('J-Drama', _jDrama),
    _HomeRow('Top Rated Movies', topRatedMoviesProvider),
    _HomeRow('Thai Drama', _thDrama),
    _HomeRow('Turkish Drama', _trDrama),
    _HomeRow('Pakistani Drama', _pkDrama),
    _HomeRow('Upcoming Anime', upcomingAnimeProvider),
  ];

  static final FutureProvider<List<MediaModel>> _kDrama = dramaByCountryProvider('KR');
  static final FutureProvider<List<MediaModel>> _cDrama = dramaByCountryProvider('CN');
  static final FutureProvider<List<MediaModel>> _jDrama = dramaByCountryProvider('JP');
  static final FutureProvider<List<MediaModel>> _thDrama = dramaByCountryProvider('TH');
  static final FutureProvider<List<MediaModel>> _trDrama = dramaByCountryProvider('TR');
  static final FutureProvider<List<MediaModel>> _pkDrama = dramaByCountryProvider('PK');

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (BuildContext routeContext) => screen));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.play_circle_fill_rounded, color: AppColors.accent, size: 27),
            SizedBox(width: 8),
            Text('AniSere'),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'BDIX servers',
            icon: const Icon(Icons.dns_outlined),
            onPressed: () => _open(context, const BdixScreen()),
          ),
          IconButton(
            tooltip: 'Downloads',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => _open(context, const DownloadsScreen()),
          ),
          IconButton(
            tooltip: 'Torrents',
            icon: const Icon(Icons.downloading_outlined),
            onPressed: () => _open(context, const TorrentsScreen()),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(context, const SettingsScreen()),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 32),
        // Rows far below the fold are built (and loaded) only when they come close.
        itemCount: _rows.length + 3,
        itemBuilder: (BuildContext context, int index) {
          if (index == 0) {
            return const HeroCarousel();
          }
          if (index == 1) {
            return const TmdbKeyBanner();
          }
          if (index == 2) {
            return const ContinueWatchingRow();
          }
          final _HomeRow row = _rows[index - 3];
          return _ProviderSection(row: row);
        },
      ),
    );
  }
}

class _ProviderSection extends ConsumerWidget {
  const _ProviderSection({required this.row});

  final _HomeRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MediaSection(
      title: row.title,
      items: ref.watch(row.provider),
      onRetry: () => ref.invalidate(row.provider),
      onTap: (MediaModel media) => openDetails(context, media),
    );
  }
}
