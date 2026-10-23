import 'dart:async';
import 'dart:io' show Platform;

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/utils/format_duration.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/track_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Full-screen video player with custom controls, built on media_kit (libmpv).
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.source});

  final PlaybackSource source;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const Duration _hideDelay = Duration(seconds: 4);
  static const List<BoxFit> _fits = <BoxFit>[BoxFit.contain, BoxFit.cover, BoxFit.fill];

  late final Player _player;
  late final VideoController _video;
  final List<StreamSubscription<dynamic>> _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _hideTimer;
  bool _controlsVisible = true;
  int _fitIndex = 0;
  String? _error;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  String get _fitLabel {
    switch (_fits[_fitIndex]) {
      case BoxFit.contain:
        return 'Fit';
      case BoxFit.cover:
        return 'Crop';
      default:
        return 'Stretch';
    }
  }

  @override
  void initState() {
    super.initState();
    if (_isMobile) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    _player = Player();
    _video = VideoController(_player);
    _subscriptions.add(_player.stream.error.listen(_onError));
    _subscriptions.add(_player.stream.completed.listen(_onCompleted));
    _subscriptions.add(_player.stream.playing.listen(_onPlaying));
    _open();
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      subscription.cancel();
    }
    _player.dispose();
    if (_isMobile) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  Future<void> _open() async {
    final Map<String, String> headers = widget.source.headers;
    try {
      await _player.open(
        Media(widget.source.url, httpHeaders: headers.isEmpty ? null : headers),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open this stream.');
      }
    }
  }

  void _retry() {
    setState(() => _error = null);
    _open();
  }

  void _onError(String message) {
    if (mounted) {
      setState(() => _error = message);
    }
  }

  void _onCompleted(bool completed) {
    if (completed && mounted) {
      setState(() => _controlsVisible = true);
    }
  }

  void _onPlaying(bool playing) {
    if (!mounted) {
      return;
    }
    if (playing) {
      _scheduleHide();
    } else {
      setState(() => _controlsVisible = true);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_hideDelay, () {
      if (mounted && _player.state.playing) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleHide();
    }
  }

  void _seekBy(Duration delta) {
    final Duration duration = _player.state.duration;
    Duration target = _player.state.position + delta;
    if (target < Duration.zero) {
      target = Duration.zero;
    }
    if (duration > Duration.zero && target > duration) {
      target = duration;
    }
    _player.seek(target);
    _scheduleHide();
  }

  void _cycleFit() {
    setState(() => _fitIndex = (_fitIndex + 1) % _fits.length);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _isReal(String id) => id != 'auto' && id != 'no';

  String _videoLabel(VideoTrack track) {
    final int? height = track.h;
    final int? bitrate = track.bitrate;
    if (height != null && height > 0) {
      final String kbps =
          bitrate != null && bitrate > 0 ? ' • ${(bitrate / 1000).round()} kbps' : '';
      return '${height}p$kbps';
    }
    return track.title ?? 'Track ${track.id}';
  }

  String _namedLabel(String id, String? title, String? language) {
    final List<String> parts = <String>[
      if (title != null && title.isNotEmpty) title,
      if (language != null && language.isNotEmpty) language,
    ];
    return parts.isEmpty ? 'Track $id' : parts.join(' • ');
  }

  Future<void> _pickQuality() async {
    final List<VideoTrack> tracks =
        _player.state.tracks.video.where((VideoTrack t) => _isReal(t.id)).toList();
    if (tracks.isEmpty) {
      _toast('No other quality options for this stream.');
      return;
    }
    final String? choice = await showTrackSheet(
      context,
      title: 'Quality',
      selectedId: _player.state.track.video.id,
      options: <TrackOption>[
        const TrackOption(id: 'auto', label: 'Auto'),
        for (final VideoTrack t in tracks) TrackOption(id: t.id, label: _videoLabel(t)),
      ],
    );
    if (choice == null) {
      return;
    }
    if (choice == 'auto') {
      await _player.setVideoTrack(VideoTrack.auto());
      return;
    }
    for (final VideoTrack t in tracks) {
      if (t.id == choice) {
        await _player.setVideoTrack(t);
        return;
      }
    }
  }

  Future<void> _pickSubtitle() async {
    final List<SubtitleTrack> tracks =
        _player.state.tracks.subtitle.where((SubtitleTrack t) => _isReal(t.id)).toList();
    if (tracks.isEmpty) {
      _toast('This stream has no subtitles.');
      return;
    }
    final String? choice = await showTrackSheet(
      context,
      title: 'Subtitles',
      selectedId: _player.state.track.subtitle.id,
      options: <TrackOption>[
        const TrackOption(id: 'no', label: 'Off'),
        for (final SubtitleTrack t in tracks)
          TrackOption(id: t.id, label: _namedLabel(t.id, t.title, t.language)),
      ],
    );
    if (choice == null) {
      return;
    }
    if (choice == 'no') {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    for (final SubtitleTrack t in tracks) {
      if (t.id == choice) {
        await _player.setSubtitleTrack(t);
        return;
      }
    }
  }

  Future<void> _pickAudio() async {
    final List<AudioTrack> tracks =
        _player.state.tracks.audio.where((AudioTrack t) => _isReal(t.id)).toList();
    if (tracks.length < 2) {
      _toast('This stream has only one audio track.');
      return;
    }
    final String? choice = await showTrackSheet(
      context,
      title: 'Audio',
      selectedId: _player.state.track.audio.id,
      options: <TrackOption>[
        const TrackOption(id: 'auto', label: 'Auto'),
        for (final AudioTrack t in tracks)
          TrackOption(id: t.id, label: _namedLabel(t.id, t.title, t.language)),
      ],
    );
    if (choice == null) {
      return;
    }
    if (choice == 'auto') {
      await _player.setAudioTrack(AudioTrack.auto());
      return;
    }
    for (final AudioTrack t in tracks) {
      if (t.id == choice) {
        await _player.setAudioTrack(t);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.space): _player.playOrPause,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _seekBy(const Duration(seconds: -5)),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _seekBy(const Duration(seconds: 5)),
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Video(
                controller: _video,
                fit: _fits[_fitIndex],
                controls: NoVideoControls,
              ),
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _toggleControls,
              ),
              StreamBuilder<bool>(
                stream: _player.stream.buffering,
                initialData: _player.state.buffering,
                builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
                  final bool buffering = snapshot.data ?? false;
                  if (!buffering || _error != null) {
                    return const SizedBox.shrink();
                  }
                  return const Center(child: CircularProgressIndicator());
                },
              ),
              AnimatedOpacity(
                opacity: _controlsVisible ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !_controlsVisible,
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (PointerDownEvent event) => _scheduleHide(),
                    child: _ControlsOverlay(
                      player: _player,
                      title: widget.source.title,
                      fitLabel: _fitLabel,
                      onBack: () => Navigator.of(context).maybePop(),
                      onAudio: _pickAudio,
                      onSubtitles: _pickSubtitle,
                      onQuality: _pickQuality,
                      onFit: _cycleFit,
                      onSeekBy: _seekBy,
                    ),
                  ),
                ),
              ),
              if (_error != null)
                _ErrorOverlay(
                  message: _error!,
                  onRetry: _retry,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ControlsOverlay extends StatelessWidget {
  const _ControlsOverlay({
    required this.player,
    required this.title,
    required this.fitLabel,
    required this.onBack,
    required this.onAudio,
    required this.onSubtitles,
    required this.onQuality,
    required this.onFit,
    required this.onSeekBy,
  });

  final Player player;
  final String title;
  final String fitLabel;
  final VoidCallback onBack;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback onQuality;
  final VoidCallback onFit;
  final void Function(Duration delta) onSeekBy;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Colors.black87, Colors.transparent],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Row(
              children: <Widget>[
                IconButton(
                  tooltip: 'Back',
                  color: Colors.white,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: onBack,
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: 'Audio',
                  color: Colors.white,
                  icon: const Icon(Icons.audiotrack),
                  onPressed: onAudio,
                ),
                IconButton(
                  tooltip: 'Subtitles',
                  color: Colors.white,
                  icon: const Icon(Icons.subtitles),
                  onPressed: onSubtitles,
                ),
                IconButton(
                  tooltip: 'Quality',
                  color: Colors.white,
                  icon: const Icon(Icons.high_quality),
                  onPressed: onQuality,
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: onFit,
                  icon: const Icon(Icons.aspect_ratio),
                  label: Text(fitLabel),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  iconSize: 40,
                  color: Colors.white,
                  tooltip: 'Back 10 seconds',
                  icon: const Icon(Icons.replay_10),
                  onPressed: () => onSeekBy(const Duration(seconds: -10)),
                ),
                const SizedBox(width: 24),
                StreamBuilder<bool>(
                  stream: player.stream.playing,
                  initialData: player.state.playing,
                  builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
                    final bool playing = snapshot.data ?? false;
                    return IconButton(
                      iconSize: 64,
                      color: Colors.white,
                      tooltip: playing ? 'Pause' : 'Play',
                      icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_filled),
                      onPressed: player.playOrPause,
                    );
                  },
                ),
                const SizedBox(width: 24),
                IconButton(
                  iconSize: 40,
                  color: Colors.white,
                  tooltip: 'Forward 10 seconds',
                  icon: const Icon(Icons.forward_10),
                  onPressed: () => onSeekBy(const Duration(seconds: 10)),
                ),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: <Color>[Colors.black87, Colors.transparent],
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: _SeekBar(player: player),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.player});

  final Player player;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  /// Slider position (milliseconds) while the user is dragging; null otherwise.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final Player player = widget.player;
    return StreamBuilder<Duration>(
      stream: player.stream.duration,
      initialData: player.state.duration,
      builder: (BuildContext context, AsyncSnapshot<Duration> durationSnapshot) {
        final Duration duration = durationSnapshot.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: player.stream.position,
          initialData: player.state.position,
          builder: (BuildContext context, AsyncSnapshot<Duration> positionSnapshot) {
            final Duration position = positionSnapshot.data ?? Duration.zero;
            final bool seekable = duration > Duration.zero;
            final double upper = seekable ? duration.inMilliseconds.toDouble() : 1.0;
            final double current =
                (_dragValue ?? position.inMilliseconds.toDouble()).clamp(0.0, upper).toDouble();
            final Duration shown = _dragValue == null
                ? position
                : Duration(milliseconds: _dragValue!.round());
            return Row(
              children: <Widget>[
                Text(formatDuration(shown)),
                Expanded(
                  child: Slider(
                    value: current,
                    max: upper,
                    onChangeStart: seekable
                        ? (double value) => setState(() => _dragValue = value)
                        : null,
                    onChanged: seekable
                        ? (double value) => setState(() => _dragValue = value)
                        : null,
                    onChangeEnd: seekable
                        ? (double value) {
                            player.seek(Duration(milliseconds: value.round()));
                            setState(() => _dragValue = null);
                          }
                        : null,
                  ),
                ),
                Text(formatDuration(duration)),
              ],
            );
          },
        );
      },
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, size: 40, color: AppColors.accent),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(onPressed: onBack, child: const Text('Back')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
