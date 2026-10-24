import 'dart:async';
import 'dart:io' show Platform;

import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:libtorrent_flutter/libtorrent_flutter.dart'
    show FileInfo, LibtorrentFlutter, StreamInfo, TorrentInfo, TorrentStateX;

/// [TorrentEngine] backed by libtorrent (package `libtorrent_flutter`).
///
/// The native engine only starts on the first torrent action, never at app start.
class LibtorrentEngine implements TorrentEngine {
  final StreamController<Map<int, TorrentStatus>> _torrentUpdates =
      StreamController<Map<int, TorrentStatus>>.broadcast();
  final StreamController<Map<int, TorrentStreamStatus>> _streamUpdates =
      StreamController<Map<int, TorrentStreamStatus>>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void>? _initializing;
  bool _ready = false;

  /// Streaming cache limit on phones, so memory stays small.
  static int get _cacheBytes => (Platform.isAndroid || Platform.isIOS) ? 256 * 1024 * 1024 : 0;

  LibtorrentFlutter get _engine => LibtorrentFlutter.instance;

  @override
  Future<void> ensureInitialized() async {
    if (_ready) {
      return;
    }
    await (_initializing ??= _init());
  }

  Future<void> _init() async {
    try {
      if (!LibtorrentFlutter.isInitialized) {
        await LibtorrentFlutter.init();
      }
      _subscriptions.add(
        _engine.torrentUpdates.listen((Map<int, TorrentInfo> updates) {
          _torrentUpdates.add(_mapTorrents(updates));
        }),
      );
      _subscriptions.add(
        _engine.streamUpdates.listen((Map<int, StreamInfo> updates) {
          _streamUpdates.add(_mapStreams(updates));
        }),
      );
      _ready = true;
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  void _requireReady() {
    if (!_ready) {
      throw StateError('The torrent engine is not started.');
    }
  }

  @override
  Stream<Map<int, TorrentStatus>> get torrentUpdates => _torrentUpdates.stream;

  @override
  Stream<Map<int, TorrentStreamStatus>> get streamUpdates => _streamUpdates.stream;

  @override
  Map<int, TorrentStatus> get torrents {
    if (!_ready) {
      return const <int, TorrentStatus>{};
    }
    return _mapTorrents(_engine.torrents);
  }

  @override
  Map<int, TorrentStreamStatus> get streams {
    if (!_ready) {
      return const <int, TorrentStreamStatus>{};
    }
    return _mapStreams(_engine.streams);
  }

  @override
  int addMagnet(String magnet) {
    _requireReady();
    return _engine.addMagnet(magnet);
  }

  @override
  int addTorrentFile(String path) {
    _requireReady();
    return _engine.addTorrentFile(path);
  }

  @override
  List<TorrentFileEntry> files(int torrentId) {
    _requireReady();
    return <TorrentFileEntry>[
      for (final FileInfo file in _engine.getFiles(torrentId))
        TorrentFileEntry(
          index: file.index,
          name: file.name,
          size: file.size,
          isStreamable: file.isStreamable,
        ),
    ];
  }

  @override
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1}) {
    _requireReady();
    return _mapStream(
      _engine.startStream(torrentId, fileIndex: fileIndex, maxCacheBytes: _cacheBytes),
    );
  }

  @override
  void stopStream(int streamId) {
    if (_ready) {
      _engine.stopStream(streamId);
    }
  }

  @override
  void pause(int torrentId) {
    _requireReady();
    _engine.pauseTorrent(torrentId);
  }

  @override
  void resume(int torrentId) {
    _requireReady();
    _engine.resumeTorrent(torrentId);
  }

  @override
  void remove(int torrentId) {
    _requireReady();
    _engine.removeTorrent(torrentId, deleteFiles: true);
  }

  Future<void> dispose() async {
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _torrentUpdates.close();
    await _streamUpdates.close();
  }

  static Map<int, TorrentStatus> _mapTorrents(Map<int, TorrentInfo> source) {
    return <int, TorrentStatus>{
      for (final MapEntry<int, TorrentInfo> entry in source.entries)
        entry.key: _mapTorrent(entry.value),
    };
  }

  static Map<int, TorrentStreamStatus> _mapStreams(Map<int, StreamInfo> source) {
    return <int, TorrentStreamStatus>{
      for (final MapEntry<int, StreamInfo> entry in source.entries)
        entry.key: _mapStream(entry.value),
    };
  }

  static TorrentStatus _mapTorrent(TorrentInfo info) {
    return TorrentStatus(
      id: info.id,
      name: info.name,
      stateLabel: info.state.label,
      progress: info.progress,
      downloadRate: info.downloadRate,
      uploadRate: info.uploadRate,
      totalDone: info.totalDone,
      totalWanted: info.totalWanted,
      peers: info.numPeers,
      seeds: info.numSeeds,
      isPaused: info.isPaused,
      isFinished: info.isFinished,
      hasMetadata: info.hasMetadata,
      error: info.errorMsg.isEmpty ? null : info.errorMsg,
    );
  }

  static TorrentStreamStatus _mapStream(StreamInfo info) {
    return TorrentStreamStatus(
      streamId: info.id,
      torrentId: info.torrentId,
      fileIndex: info.fileIndex,
      url: info.url,
      isReady: info.isReady,
      bufferFraction: info.bufferPct.clamp(0.0, 1.0).toDouble(),
      downloadRate: info.downloadRate,
      peers: info.activePeers,
    );
  }
}
