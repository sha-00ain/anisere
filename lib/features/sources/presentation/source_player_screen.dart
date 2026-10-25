import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:anisere/features/sources/application/source_providers.dart';
import 'package:anisere/features/sources/application/source_session.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:anisere/features/sources/presentation/source_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the player for [media] with source buttons: it tries the sources by priority, and
/// switches to the next one when a source finds nothing, times out or fails to play. The user
/// can also tap another source at any time.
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

  SourceSession? _session;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final List<SourceProvider> providers = await ref.read(sourceProvidersProvider.future);
      if (!mounted) {
        return;
      }
      final SourceSession session = SourceSession(media: widget.media, providers: providers);
      setState(() => _session = session);
      session.autoStart();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SourceSession? session = _session;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.media.title)),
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
          return _SearchingView(media: widget.media, session: session);
        }
        return PlayerScreen(
          source: PlaybackSource(
            url: stream.url,
            title: '${widget.media.title} • ${stream.label}',
            headers: stream.headers,
          ),
          sourceBar: SourceBar(session: session),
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
