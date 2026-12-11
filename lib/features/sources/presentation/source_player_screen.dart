import 'dart:math' as math;

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/downloads/presentation/download_options_sheet.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:anisere/features/player/presentation/embed_player_view.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/application/source_session_cache.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:anisere/features/sources/presentation/source_bar.dart';
import 'package:anisere/features/sources/presentation/watch_navigator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the player for [media] with source buttons under it. The source that worked last time
/// (the primary source) opens first, with no search. Otherwise the instant embedded servers open
/// first and the sources that search a server come after them. When a source fails the next one
/// takes over, and the user can tap any source at any time.
void openSourcePlayer(BuildContext context, MediaModel media) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext routeContext) => SourcePlayerScreen(media: media),
    ),
  );
}

class SourcePlayerScreen extends ConsumerStatefulWidget {
  const SourcePlayerScreen({super.key, required this.media});

  final MediaModel media;

  @override
  ConsumerState<SourcePlayerScreen> createState() => _SourcePlayerScreenState();
}

class _SourcePlayerScreenState extends ConsumerState<SourcePlayerScreen> {
  /// How long a stream may take to start playing before the next source is tried.
  static const Duration _startTimeout = Duration(seconds: 15);

  late final SourceSessionCache _cache;
  late MediaModel _media;
  SourceSession? _session;
  Object? _error;
  bool _acquired = false;

  @override
  void initState() {
    super.initState();
    _cache = ref.read(sourceSessionCacheProvider);
    _media = widget.media;
    _start();
  }

  Future<void> _start() async {
    try {
      // The details screen already started this session in the background, so it is usually
      // ready (or nearly) by now.
      final SourceSession session = await _cache.acquire(_media);
      if (!mounted) {
        _cache.release(_media);
        return;
      }
      _acquired = true;
      setState(() => _session = session);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  /// The user picked another season or episode: load its session and show it (the page stays
  /// as it is until the new session is ready).
  Future<void> _switchTo(MediaModel next) async {
    if (SourceSessionCache.keyOf(next) == SourceSessionCache.keyOf(_media)) {
      return;
    }
    try {
      final SourceSession session = await _cache.acquire(next);
      if (!mounted) {
        _cache.release(next);
        return;
      }
      if (_acquired) {
        _cache.release(_media);
      }
      _acquired = true;
      setState(() {
        _media = next;
        _session = session;
      });
    } catch (error) {
      debugPrint('Could not switch episode: $error');
    }
  }

  @override
  void dispose() {
    if (_acquired) {
      _cache.release(_media);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SourceSession? session = _session;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(_media.title)),
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : const Text('Could not load the sources.'),
        ),
      );
    }
    return ListenableBuilder(
      listenable: session,
      builder: (BuildContext context, Widget? child) {
        final SourceStream? stream = session.currentStream;
        if (stream == null) {
          return _SearchingView(media: _media, session: session);
        }
        if (stream.isEmbed) {
          return _EmbedWatchPage(
            media: _media,
            session: session,
            stream: stream,
            onSelectMedia: _switchTo,
          );
        }
        return PlayerScreen(
          source: PlaybackSource(
            url: stream.url,
            title: '${_media.title} • ${stream.label}',
            headers: stream.headers,
            subtitles: <ExternalSubtitle>[
              for (int i = 0; i < stream.subtitles.length; i++)
                ExternalSubtitle(url: stream.subtitles[i], label: 'Subtitle ${i + 1}'),
            ],
            mediaId: _media.uid,
            seasonNumber: _media.seasonNumber,
            episodeNumber: _media.episodeNumber,
            media: _media,
          ),
          sourceBar: SourceBar(
            session: session,
            onDownload: () {
              final String? currentId = session.currentId;
              showDownloadOptionsSheet(
                context,
                _media,
                preResolvedStreams: currentId == null ? null : session.streamsOf(currentId),
              );
            },
          ),
          onPlaybackError: session.reportFailure,
          startTimeout: _startTimeout,
        );
      },
    );
  }
}

/// Shown while no source has a stream yet: progress, or why nothing worked.
class _SearchingView extends StatelessWidget {
  const _SearchingView({required this.media, required this.session});

  final MediaModel media;
  final SourceSession session;

  String _statusText(SourceProvider provider) {
    switch (session.statusOf(provider.id)) {
      case SourceStatus.idle:
        return 'Waiting';
      case SourceStatus.resolving:
        return 'Looking...';
      case SourceStatus.ready:
        return 'Found';
      case SourceStatus.failed:
        return session.errorOf(provider.id) ?? 'Failed';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool done = !session.isSearching && session.allFailed;
    return Scaffold(
      appBar: AppBar(title: Text(media.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (session.providers.isEmpty)
            const Text('No sources are available for this title.')
          else if (done)
            const Text('No source worked for this title. Tap a source to try it again.')
          else ...<Widget>[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Looking for sources...'),
          ],
          const SizedBox(height: 16),
          for (final SourceProvider provider in session.providers)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(provider.name),
              subtitle: Text(
                _statusText(provider),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              trailing: IconButton(
                tooltip: 'Try again',
                icon: const Icon(Icons.refresh),
                onPressed: () => session.select(provider.id),
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'You can also play a link or a torrent from the title page.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}


/// The watch page for an embedded server: the player on top, the source buttons under it
/// (like the reference watch page). Wide windows keep the same layout, centred.
class _EmbedWatchPage extends StatefulWidget {
  const _EmbedWatchPage({
    required this.media,
    required this.session,
    required this.stream,
    required this.onSelectMedia,
  });

  final MediaModel media;
  final SourceSession session;
  final SourceStream stream;

  /// Called when the user taps another season's episode.
  final ValueChanged<MediaModel> onSelectMedia;

  @override
  State<_EmbedWatchPage> createState() => _EmbedWatchPageState();
}

class _EmbedWatchPageState extends State<_EmbedWatchPage> {
  int _reloadToken = 0;

  /// The season tab being looked at (null: the playing season).
  final BrowseKey _browse = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _browse.dispose();
    super.dispose();
  }

  void _pickEpisode(MediaModel next) {
    _browse.value = null;
    widget.onSelectMedia(next);
  }

  @override
  Widget build(BuildContext context) {
    final SourceSession session = widget.session;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.media.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: 'Reload player',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _reloadToken++),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = math.min(constraints.maxWidth, 1180);
            final double playerHeight = math.min(width * 9 / 16, constraints.maxHeight * 0.62);
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: Column(
                  children: <Widget>[
                    SizedBox(
                      height: playerHeight,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(width < 700 ? 0 : 14),
                        child: EmbedPlayerView(
                          url: widget.stream.url,
                          reloadToken: _reloadToken,
                          onPlaybackError: session.reportFailure,
                          onLoaded: session.confirmCurrent,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: <Widget>[
                          const _NoticeBar(),
                          const SizedBox(height: 14),
                          Text(
                            widget.media.title,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Playing: ${widget.stream.label}',
                            style: const TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 16),
                          WatchSeasonTabs(media: widget.media, browse: _browse),
                          SourceBar(session: session),
                          WatchEpisodeGrid(
                            media: widget.media,
                            browse: _browse,
                            onSelect: _pickEpisode,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NoticeBar extends StatelessWidget {
  const _NoticeBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: const Row(
        children: <Widget>[
          Icon(Icons.flag_outlined, size: 18, color: AppColors.textPrimary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Video not working? Pick another server below. The one that works is remembered.',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
