import 'dart:async';
import 'dart:io';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/utils/format_bytes.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:anisere/features/torrent/application/torrent_playback.dart';
import 'package:anisere/features/torrent/application/torrent_providers.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the progress of starting a torrent stream (info, file choice, buffering)
/// and opens the player when it is ready.
Future<void> showTorrentPlayDialog(
  BuildContext context, {
  required int torrentId,
  required String title,
  int? fileIndex,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) =>
        TorrentPlayDialog(torrentId: torrentId, title: title, fileIndex: fileIndex),
  );
}

class TorrentPlayDialog extends ConsumerStatefulWidget {
  const TorrentPlayDialog({
    super.key,
    required this.torrentId,
    required this.title,
    this.fileIndex,
  });

  final int torrentId;
  final String title;
  final int? fileIndex;

  @override
  ConsumerState<TorrentPlayDialog> createState() => _TorrentPlayDialogState();
}

class _TorrentPlayDialogState extends ConsumerState<TorrentPlayDialog> {
  late final TorrentEngine _engine;
  late final TorrentPlayback _playback;
  late final NavigatorState _navigator;
  String _message = 'Fetching torrent info...';
  double? _progress;
  String? _error;
  List<TorrentFileEntry>? _choices;
  Completer<int?>? _choice;
  bool _cancelled = false;
  int? _streamId;

  @override
  void initState() {
    super.initState();
    _engine = ref.read(torrentEngineProvider);
    _playback = ref.read(torrentPlaybackProvider);
    _navigator = Navigator.of(context);
    _run();
  }

  Future<void> _run() async {
    try {
      await _playback.waitForMetadata(
        widget.torrentId,
        isCancelled: () => _cancelled,
        onStatus: (TorrentStatus status) {
          if (mounted) {
            setState(() => _message = 'Fetching torrent info... ${status.peers} peers');
          }
        },
      );
      if (!mounted || _cancelled) {
        return;
      }

      final List<TorrentFileEntry> files = _playback.playableFiles(widget.torrentId);
      if (files.isEmpty) {
        throw const ApiException('This torrent has no playable video file.');
      }
      int fileIndex = widget.fileIndex ?? files.first.index;
      if (widget.fileIndex == null && files.length > 1) {
        final Completer<int?> completer = Completer<int?>();
        setState(() {
          _choices = files;
          _choice = completer;
        });
        final int? chosen = await completer.future;
        if (chosen == null || !mounted || _cancelled) {
          return;
        }
        fileIndex = chosen;
        setState(() => _choices = null);
      }

      setState(() {
        _message = 'Starting stream...';
        _progress = null;
      });
      final TorrentStreamStatus started = _playback.start(widget.torrentId, fileIndex);
      _streamId = started.streamId;
      final TorrentStreamStatus ready = await _playback.waitUntilReady(
        started.streamId,
        isCancelled: () => _cancelled,
        onStatus: (TorrentStreamStatus status) {
          if (mounted) {
            setState(() {
              _message = 'Buffering... ${status.peers} peers, ${formatSpeed(status.downloadRate)}';
              _progress = status.bufferFraction;
            });
          }
        },
      );
      if (!mounted || _cancelled) {
        return;
      }

      final List<ExternalSubtitle> subs = <ExternalSubtitle>[
        for (final TorrentFileEntry f in _engine.files(widget.torrentId))
          if (f.isSubtitle && f.path != null && File(f.path!).existsSync())
            ExternalSubtitle(url: f.path!, label: f.name.split('/').last),
      ];

      final int streamId = started.streamId;
      final PlaybackSource source = PlaybackSource(
        url: ready.url,
        title: widget.title,
        subtitles: subs,
      );
      _navigator.pop();
      _navigator.push(
        MaterialPageRoute<void>(
          builder: (BuildContext routeContext) => PlayerScreen(
            source: source,
            onClosed: () => _engine.stopStream(streamId),
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted && !_cancelled) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && !_cancelled) {
        setState(() => _error = 'Something went wrong while starting the stream.');
      }
    }
  }

  void _cancel() {
    _cancelled = true;
    final int? streamId = _streamId;
    if (streamId != null) {
      _engine.stopStream(streamId);
    }
    final Completer<int?>? choice = _choice;
    if (choice != null && !choice.isCompleted) {
      choice.complete(null);
    }
    _navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final List<TorrentFileEntry>? choices = _choices;
    final Widget content;
    if (choices != null) {
      content = SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Choose a file to play'),
            ),
            for (final TorrentFileEntry file in choices)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(formatBytes(file.size)),
                onTap: () {
                  final Completer<int?>? choice = _choice;
                  if (choice != null && !choice.isCompleted) {
                    choice.complete(file.index);
                  }
                },
              ),
          ],
        ),
      );
    } else if (_error != null) {
      content = Text(_error!);
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LinearProgressIndicator(value: _progress),
          const SizedBox(height: 12),
          Text(_message),
        ],
      );
    }
    return AlertDialog(
      title: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: content,
      actions: <Widget>[
        TextButton(
          onPressed: _cancel,
          child: Text(_error != null ? 'Close' : 'Cancel'),
        ),
      ],
    );
  }
}
