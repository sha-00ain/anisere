import 'dart:async';
import 'dart:io' show Platform;

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/utils/format_duration.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/personalization/data/personalization_storage.dart';
import 'package:anisere/features/player/application/playback_position_service.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/track_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Full-screen universal video player with custom controls, built on media_kit (libmpv).
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.source,
    this.onClosed,
    this.sourceBar,
    this.onPlaybackError,
    this.startTimeout,
  });

  /// What to play. When it changes (a different address) the player opens the new one.
  final PlaybackSource source;

  /// Called when the player is closed (e.g. to stop a torrent stream).
  final VoidCallback? onClosed;

  /// A row of source buttons shown above the seek bar and on the error screen.
  final Widget? sourceBar;

  /// Called when the stream fails or does not start in [startTimeout], so the caller can switch
  /// to another source.
  final VoidCallback? onPlaybackError;

  /// How long to wait for playback to start before reporting an error (null = no limit).
  final Duration? startTimeout;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const Duration _hideDelay = Duration(seconds: 4);
  static const List<BoxFit> _fits = <BoxFit>[BoxFit.contain, BoxFit.cover, BoxFit.fill];
  static const List<double> _speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  late Player _player;
  late VideoController _video;
  final List<StreamSubscription<dynamic>> _subscriptions = <StreamSubscription<dynamic>>[];
  final List<String> _logs = <String>[];
  final PlaybackPositionService _positionService = PlaybackPositionService();
  final PersonalizationService _personalizationService = PersonalizationService();
  Timer? _positionSaveTimer;
  bool _software = false;
  int _generation = 0;
  Timer? _startTimer;
  bool _started = false;
  Timer? _hideTimer;
  bool _controlsVisible = true;
  int _fitIndex = 0;
  double _playbackSpeed = 1.0;
  String? _error;
  String? _doubleTapIndicator;
  Timer? _doubleTapTimer;
  bool _hasResumed = false;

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
    _createPlayer();
    _open();
    _scheduleHide();
    _startPositionSaveTimer();
  }

  void _startPositionSaveTimer() {
    _positionSaveTimer?.cancel();
    _positionSaveTimer = Timer.periodic(const Duration(seconds: 4), (Timer timer) {
      if (!mounted || !_player.state.playing) return;
      _saveCurrentProgress();
    });
  }

  void _saveCurrentProgress() {
    if (widget.source.isLive) return;
    final Duration pos = _player.state.position;
    final Duration dur = _player.state.duration;
    if (dur <= Duration.zero) return;

    _positionService.savePosition(
      id: widget.source.mediaId ?? widget.source.url,
      position: pos,
      duration: dur,
    );
    final MediaModel? media = widget.source.media;
    if (media != null) {
      _personalizationService.recordProgress(media, pos, dur);
    }
  }

  @override
  void didUpdateWidget(PlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.url != widget.source.url) {
      _error = null;
      _logs.clear();
      _hasResumed = false;
      _open();
    }
  }

  @override
  void dispose() {
    AppLog.info('player closing: ${widget.source.title}', 'player');
    _saveCurrentProgress();
    _positionSaveTimer?.cancel();
    _startTimer?.cancel();
    _hideTimer?.cancel();
    _doubleTapTimer?.cancel();
    _disposePlayerLater();
    widget.onClosed?.call();
    if (_isMobile) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  void _createPlayer() {
    // A 64 MB buffer (the default is 32 MB) rides out the short slow-downs of BDIX and live streams.
    _player = Player(
      configuration: const PlayerConfiguration(
        logLevel: MPVLogLevel.warn,
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _video = VideoController(
      _player,
      configuration: VideoControllerConfiguration(enableHardwareAcceleration: !_software),
    );
    _subscriptions.add(_player.stream.error.listen(_onError));
    _subscriptions.add(_player.stream.completed.listen(_onCompleted));
    _subscriptions.add(_player.stream.playing.listen(_onPlaying));
    _subscriptions.add(_player.stream.log.listen(_onLog));
  }

  /// Frees the player when the screen closes. It is stopped now and freed a moment later, after
  /// the video surface is gone: freeing both in the same frame can crash the app on some devices.
  void _disposePlayerLater() {
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    final Player player = _player;
    unawaited(player.stop().catchError((Object error) {}));
    Timer(const Duration(milliseconds: 800), () {
      unawaited(player.dispose());
      AppLog.info('player freed', 'player');
    });
  }

  void _disposePlayer() {
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _player.dispose();
  }

  void _onLog(PlayerLog log) {
    _logs.add(log.toString());
    if (_logs.length > 40) {
      _logs.removeAt(0);
    }
  }

  /// Rebuilds the player with software (CPU) video output. Fixes black screens on some phones.
  void _retrySoftware() {
    _disposePlayer();
    _software = true;
    _logs.clear();
    _createPlayer();
    setState(() {
      _error = null;
      _generation++;
    });
    _open();
  }

  String _redactFtpCredentials(String value) {
    return value.replaceAll(
      RegExp(r'(ftp://)[^/@]+@', caseSensitive: false),
      r'$1***@',
    );
  }

  String _detailsText() {
    final StringBuffer text = StringBuffer()
      ..writeln('URL: ${_redactFtpCredentials(widget.source.url)}')
      ..writeln('Headers: ${widget.source.headers.keys.join(', ')}')
      ..writeln('Software decoding: $_software')
      ..writeln('Error: ${_error ?? 'none'}')
      ..writeln('Position: ${_player.state.position} / ${_player.state.duration}')
      ..writeln('Video tracks: ${_player.state.tracks.video.length}, '
          'audio tracks: ${_player.state.tracks.audio.length}')
      ..writeln('--- player log ---');
    for (final String line in _logs) {
      text.writeln(_redactFtpCredentials(line));
    }
    return text.toString();
  }

  Future<void> _copyDetails() async {
    await Clipboard.setData(ClipboardData(text: _detailsText()));
    if (mounted) {
      _toast('Details copied.');
    }
  }

  Future<void> _showInfo() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Playback info'),
          content: SingleChildScrollView(
            child: SelectableText(
              _detailsText(),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _copyDetails();
              },
              child: const Text('Copy'),
            ),
            if (!_software)
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  _retrySoftware();
                },
                child: const Text('Software decoding'),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _armStartTimer() {
    _startTimer?.cancel();
    final Duration? limit = widget.startTimeout;
    if (limit == null || widget.onPlaybackError == null) {
      return;
    }
    _startTimer = Timer(limit, _onStartTimeout);
  }

  void _onStartTimeout() {
    if (!mounted || _started) {
      return;
    }
    setState(() => _error = 'This source did not start in time.');
    widget.onPlaybackError?.call();
  }

  Future<void> _open() async {
    _started = false;
    _armStartTimer();
    final Uri? sourceUri = Uri.tryParse(widget.source.url);
    final bool supportsHttpHeaders =
        sourceUri?.scheme == 'http' || sourceUri?.scheme == 'https';
    final Map<String, String> headers =
        supportsHttpHeaders ? widget.source.headers : const <String, String>{};
    try {
      await _player.open(
        Media(widget.source.url, httpHeaders: headers.isEmpty ? null : headers),
      );
      // Load external subtitles if specified
      for (final ExternalSubtitle sub in widget.source.subtitles) {
        try {
          await _player.setSubtitleTrack(SubtitleTrack.uri(sub.url, title: sub.label, language: sub.language));
        } catch (_) {}
      }
      // Apply initial start position if provided
      if (widget.source.startPosition != null) {
        await _player.seek(widget.source.startPosition!);
        _hasResumed = true;
      }
    } catch (_) {
      _startTimer?.cancel();
      if (mounted) {
        setState(() => _error = 'Could not open this stream.');
        widget.onPlaybackError?.call();
      }
    }
  }

  void _retry() {
    setState(() => _error = null);
    _open();
  }

  void _onError(String message) {
    _startTimer?.cancel();
    if (mounted) {
      setState(() => _error = message);
      widget.onPlaybackError?.call();
    }
  }

  void _onCompleted(bool completed) {
    if (completed && mounted) {
      setState(() => _controlsVisible = true);
      if (widget.source.hasNextEpisode && widget.source.onNextEpisode != null) {
        widget.source.onNextEpisode?.call();
      }
    }
  }

  void _onPlaying(bool playing) {
    if (!mounted) {
      return;
    }
    if (playing) {
      _started = true;
      _startTimer?.cancel();
      _scheduleHide();
      if (!_hasResumed) {
        _hasResumed = true;
        _checkResume();
      }
    } else {
      setState(() => _controlsVisible = true);
    }
  }

  Future<void> _checkResume() async {
    final Duration? saved = await _positionService.getSavedPosition(
      widget.source.mediaId ?? widget.source.url,
    );
    if (saved != null && saved > const Duration(seconds: 5) && mounted) {
      await _player.seek(saved);
      _toast('Resumed from ${formatDuration(saved)}');
    }
  }

  Future<void> _pickSpeed() async {
    final String? choice = await showTrackSheet(
      context,
      title: 'Playback Speed',
      selectedId: '$_playbackSpeed',
      options: <TrackOption>[
        for (final double s in _speeds) TrackOption(id: '$s', label: '${s}x'),
      ],
    );
    if (choice != null) {
      final double? parsed = double.tryParse(choice);
      if (parsed != null) {
        setState(() => _playbackSpeed = parsed);
        await _player.setRate(parsed);
      }
    }
  }

  void _showDoubleTapIndicator(String label) {
    setState(() => _doubleTapIndicator = label);
    _doubleTapTimer?.cancel();
    _doubleTapTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _doubleTapIndicator = null);
    });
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
                key: ValueKey<int>(_generation),
                controller: _video,
                fit: _fits[_fitIndex],
                controls: NoVideoControls,
              ),
              LayoutBuilder(
                builder: (BuildContext ctx, BoxConstraints constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleControls,
                    onDoubleTapDown: (TapDownDetails details) {
                      final double dx = details.localPosition.dx;
                      final double width = constraints.maxWidth;
                      if (dx < width * 0.35) {
                        _seekBy(const Duration(seconds: -10));
                        _showDoubleTapIndicator('-10s');
                      } else if (dx > width * 0.65) {
                        _seekBy(const Duration(seconds: 10));
                        _showDoubleTapIndicator('+10s');
                      } else {
                        _toggleControls();
                      }
                    },
                  );
                },
              ),
              if (_doubleTapIndicator != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      _doubleTapIndicator!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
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
                      source: widget.source,
                      title: widget.source.title,
                      fitLabel: _fitLabel,
                      speedLabel: '${_playbackSpeed}x',
                      onBack: () => Navigator.of(context).maybePop(),
                      onAudio: _pickAudio,
                      onSubtitles: _pickSubtitle,
                      onQuality: _pickQuality,
                      onSpeed: _pickSpeed,
                      onFit: _cycleFit,
                      onSeekBy: _seekBy,
                      onInfo: _showInfo,
                      sourceBar: widget.sourceBar,
                    ),
                  ),
                ),
              ),
              if (_error != null)
                _ErrorOverlay(
                  message: _error!,
                  url: widget.source.url,
                  onRetry: _retry,
                  onSoftware: _software ? null : _retrySoftware,
                  onCopy: _copyDetails,
                  onBack: () => Navigator.of(context).maybePop(),
                  sourceBar: widget.sourceBar,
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
    required this.source,
    required this.title,
    required this.fitLabel,
    required this.speedLabel,
    required this.onBack,
    required this.onAudio,
    required this.onSubtitles,
    required this.onQuality,
    required this.onSpeed,
    required this.onFit,
    required this.onSeekBy,
    required this.onInfo,
    this.sourceBar,
  });

  final Player player;
  final PlaybackSource source;
  final String title;
  final String fitLabel;
  final String speedLabel;
  final VoidCallback onBack;
  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback onQuality;
  final VoidCallback onSpeed;
  final VoidCallback onFit;
  final void Function(Duration delta) onSeekBy;
  final VoidCallback onInfo;
  final Widget? sourceBar;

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
                  tooltip: 'Info',
                  color: Colors.white,
                  icon: const Icon(Icons.info_outline),
                  onPressed: onInfo,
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
                  onPressed: onSpeed,
                  icon: const Icon(Icons.speed, size: 16),
                  label: Text(speedLabel),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: onFit,
                  icon: const Icon(Icons.aspect_ratio, size: 16),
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
        StreamBuilder<Duration>(
          stream: player.stream.position,
          initialData: player.state.position,
          builder: (BuildContext context, AsyncSnapshot<Duration> posSnap) {
            final Duration pos = posSnap.data ?? Duration.zero;
            final bool inIntro = source.introStart != null &&
                source.introEnd != null &&
                pos >= source.introStart! &&
                pos <= source.introEnd!;
            final bool inOutro = source.outroStart != null && pos >= source.outroStart!;
            final bool showNext = source.hasNextEpisode && source.onNextEpisode != null;

            if (!inIntro && !inOutro && !showNext) return const SizedBox.shrink();

            return Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 24, bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (inIntro)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white24,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => player.seek(source.introEnd!),
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Skip Intro'),
                      ),
                    if (inOutro || showNext) ...<Widget>[
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: source.onNextEpisode,
                        icon: const Icon(Icons.skip_next),
                        label: const Text('Next Episode'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (sourceBar != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: sourceBar,
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: _SeekBar(player: player),
                ),
              ],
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
    required this.url,
    required this.onRetry,
    required this.onSoftware,
    required this.onCopy,
    required this.onBack,
    this.sourceBar,
  });

  final Widget? sourceBar;
  final String message;
  final String url;
  final VoidCallback onRetry;
  final VoidCallback? onSoftware;
  final VoidCallback onCopy;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final Widget? bar = sourceBar;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(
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
                  const SizedBox(height: 8),
                  SelectableText(
                    url,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                      if (onSoftware != null)
                        OutlinedButton(
                          onPressed: onSoftware,
                          child: const Text('Software decoding'),
                        ),
                      OutlinedButton(onPressed: onCopy, child: const Text('Copy details')),
                      OutlinedButton(onPressed: onBack, child: const Text('Back')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (bar != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: bar,
              ),
            ),
          ),
      ],
    );
  }
}
