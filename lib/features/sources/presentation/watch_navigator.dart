import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/data/anilist_service.dart';
import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:anisere/features/media/domain/episode_media.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The season (or anime entry) the user is looking at in the season tabs. It is the playing one
/// until the user taps another tab: the episode list shows the tab, tapping an episode plays it.
/// For a series the key is the season number, for an anime it is the AniList id of the entry.
typedef BrowseKey = ValueNotifier<int?>;

/// The key of the season/entry that [media] is playing.
int? playingKey(MediaModel media) {
  if (media.type == MediaType.movie) {
    return null;
  }
  if (media.source == MetadataSource.tmdb) {
    return media.seasonNumber ?? 1;
  }
  return media.sourceId;
}

const TextStyle _label = TextStyle(
  color: AppColors.textSecondary,
  fontWeight: FontWeight.w800,
  fontSize: 12,
  letterSpacing: 0.8,
);

/// Season tabs above the sources: the seasons of a series (with Specials last), or the seasons,
/// movies, OVAs and side stories of an anime, oldest first.
class WatchSeasonTabs extends ConsumerWidget {
  const WatchSeasonTabs({super.key, required this.media, required this.browse});

  final MediaModel media;
  final BrowseKey browse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (media.type == MediaType.movie) {
      return const SizedBox.shrink();
    }
    if (media.source == MetadataSource.tmdb) {
      return ref.watch(tmdbSeasonsProvider(media.sourceId)).maybeWhen(
            data: (List<TmdbSeason> seasons) => _tabs(_tmdbTabs(seasons)),
            orElse: () => const SizedBox.shrink(),
          );
    }
    if (media.source == MetadataSource.anilist) {
      return ref.watch(animeFranchiseProvider(media.sourceId)).maybeWhen(
            data: (List<AnimeEntry> entries) => _tabs(_animeTabs(entries)),
            orElse: () => const SizedBox.shrink(),
          );
    }
    return const SizedBox.shrink();
  }

  List<_Tab> _tmdbTabs(List<TmdbSeason> seasons) {
    final List<TmdbSeason> regular = seasons.where((TmdbSeason s) => s.seasonNumber >= 1).toList()
      ..sort((TmdbSeason a, TmdbSeason b) => a.seasonNumber.compareTo(b.seasonNumber));
    final List<TmdbSeason> specials =
        seasons.where((TmdbSeason s) => s.seasonNumber == 0 && s.episodeCount > 0).toList();
    return <_Tab>[
      for (final TmdbSeason s in regular)
        _Tab(key: s.seasonNumber, label: 'Season ${s.seasonNumber}', tip: s.name),
      for (final TmdbSeason s in specials) _Tab(key: 0, label: 'Specials', tip: s.name),
    ];
  }

  List<_Tab> _animeTabs(List<AnimeEntry> entries) {
    final Map<String, int> counts = <String, int>{};
    final List<_Tab> tabs = <_Tab>[];
    for (final AnimeEntry entry in entries) {
      final String base = switch (entry.format) {
        'TV' || 'TV_SHORT' => 'Season',
        'MOVIE' => 'Movie',
        'OVA' => 'OVA',
        'ONA' => 'ONA',
        'SPECIAL' => 'Special',
        _ => 'Side story',
      };
      final int n = (counts[base] ?? 0) + 1;
      counts[base] = n;
      tabs.add(
        _Tab(
          key: entry.media.sourceId,
          label: base == 'Season' || n > 1 ? '$base $n' : base,
          tip: entry.media.title,
        ),
      );
    }
    return tabs;
  }

  Widget _tabs(List<_Tab> tabs) {
    if (tabs.length < 2) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ListenableBuilder(
        listenable: browse,
        builder: (BuildContext context, Widget? child) {
          final int? shown = browse.value ?? playingKey(media);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(
                width: 124,
                child: Padding(
                  padding: EdgeInsets.only(top: 9),
                  child: Text('SEASONS', style: _label),
                ),
              ),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final _Tab tab in tabs)
                      Tooltip(
                        message: tab.tip,
                        child: _Pill(
                          label: tab.label,
                          selected: tab.key == shown,
                          onTap: () => browse.value = tab.key,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tab {
  const _Tab({required this.key, required this.label, required this.tip});

  final int key;
  final String label;
  final String tip;
}

/// The episodes of the chosen season below the sources. Tapping one plays it.
class WatchEpisodeGrid extends ConsumerWidget {
  const WatchEpisodeGrid({
    super.key,
    required this.media,
    required this.browse,
    required this.onSelect,
  });

  final MediaModel media;
  final BrowseKey browse;

  /// Called with the media of the tapped episode.
  final ValueChanged<MediaModel> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (media.type == MediaType.movie) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: browse,
      builder: (BuildContext context, Widget? child) {
        final int? shown = browse.value ?? playingKey(media);
        if (media.source == MetadataSource.tmdb) {
          return _tmdb(ref, shown ?? 1);
        }
        if (media.source == MetadataSource.anilist) {
          return _anime(ref, shown ?? media.sourceId);
        }
        return _numbers(
          count: media.episodeCount ?? 12,
          playing: media.episodeNumber ?? 1,
          isPlayingSeason: true,
          pick: (int ep) => onSelect(animeEpisodeMedia(media, ep)),
        );
      },
    );
  }

  Widget _tmdb(WidgetRef ref, int season) {
    final AsyncValue<List<TmdbEpisode>> episodes =
        ref.watch(tmdbEpisodesProvider((tvId: media.sourceId, season: season)));
    final bool playingSeason = (media.seasonNumber ?? 1) == season;
    return episodes.when(
      loading: () => const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
      error: (Object error, StackTrace stack) =>
          const Text('Episode list unavailable.', style: TextStyle(color: AppColors.textSecondary)),
      data: (List<TmdbEpisode> items) => _numbers(
        count: items.length,
        numbers: <int>[for (final TmdbEpisode e in items) e.episodeNumber],
        names: <int, String>{for (final TmdbEpisode e in items) e.episodeNumber: e.name},
        playing: media.episodeNumber ?? 1,
        isPlayingSeason: playingSeason,
        pick: (int ep) {
          final TmdbEpisode? episode = items.where((TmdbEpisode e) => e.episodeNumber == ep).firstOrNull;
          onSelect(
            tmdbEpisodeMedia(
              media,
              season: season,
              episode: ep,
              episodeName: episode?.name,
              overview: episode?.overview,
              still: episode?.stillUrl,
            ),
          );
        },
      ),
    );
  }

  Widget _anime(WidgetRef ref, int entryId) {
    final AsyncValue<List<AnimeEntry>> franchise = ref.watch(animeFranchiseProvider(media.sourceId));
    final AnimeEntry? entry = franchise.maybeWhen(
      data: (List<AnimeEntry> entries) =>
          entries.where((AnimeEntry e) => e.media.sourceId == entryId).firstOrNull,
      orElse: () => null,
    );
    final MediaModel target = entry?.media ?? media;
    return _numbers(
      count: target.episodeCount ?? 12,
      playing: media.episodeNumber ?? 1,
      isPlayingSeason: target.sourceId == media.sourceId,
      pick: (int ep) => onSelect(animeEpisodeMedia(target, ep)),
    );
  }

  Widget _numbers({
    required int count,
    required int playing,
    required bool isPlayingSeason,
    required ValueChanged<int> pick,
    List<int>? numbers,
    Map<int, String>? names,
  }) {
    final List<int> list = numbers ?? <int>[for (int i = 1; i <= count.clamp(1, 300); i++) i];
    if (list.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(
            width: 124,
            child: Padding(padding: EdgeInsets.only(top: 9), child: Text('EPISODES', style: _label)),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final int ep in list)
                  Tooltip(
                    message: names?[ep] ?? 'Episode $ep',
                    child: _Pill(
                      label: '$ep',
                      selected: isPlayingSeason && ep == playing,
                      minWidth: 46,
                      onTap: () => pick(ep),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap, this.minWidth = 0});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : AppColors.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? AppColors.accent : AppColors.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
