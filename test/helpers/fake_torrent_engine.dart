import 'dart:async';

import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_input.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';

/// In-memory [TorrentEngine] for tests. Change the maps to simulate progress.
class FakeTorrentEngine implements TorrentEngine {
  final StreamController<Map<int, TorrentStatus>> _torrentController =
      StreamController<Map<int, TorrentStatus>>.broadcast();
  final StreamController<Map<int, TorrentStreamStatus>> _streamController =
      StreamController<Map<int, TorrentStreamStatus>>.broadcast();

  final Map<int, TorrentStatus> torrentMap = <int, TorrentStatus>{};
  final Map<int, TorrentStreamStatus> streamMap = <int, TorrentStreamStatus>{};
  final Map<int, List<TorrentFileEntry>> fileMap = <int, List<TorrentFileEntry>>{};
  final List<String> calls = <String>[];

  /// When set, [ensureInitialized] throws it.
  Object? initError;

  int _nextTorrent = 1;
  int _nextStream = 1;

  /// Sends the current torrents to everyone listening to [torrentUpdates].
  void emitTorrents() => _torrentController.add(Map<int, TorrentStatus>.of(torrentMap));

  /// Marks a stream as ready to play.
  void markReady(int streamId) {
    final TorrentStreamStatus old = streamMap[streamId]!;
    streamMap[streamId] = TorrentStreamStatus(
      streamId: old.streamId,
      torrentId: old.torrentId,
      fileIndex: old.fileIndex,
      url: old.url,
      isReady: true,
      bufferFraction: 1,
    );
  }

  @override
  Future<void> ensureInitialized() async {
    calls.add('init');
    final Object? error = initError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Stream<Map<int, TorrentStatus>> get torrentUpdates => _torrentController.stream;

  @override
  Stream<Map<int, TorrentStreamStatus>> get streamUpdates => _streamController.stream;

  @override
  Map<int, TorrentStatus> get torrents => torrentMap;

  @override
  Map<int, TorrentStreamStatus> get streams => streamMap;

  @override
  int addMagnet(String magnet) {
    calls.add('addMagnet');
    final int id = _nextTorrent++;
    torrentMap[id] = TorrentStatus(id: id, name: magnetName(magnet) ?? 'Torrent $id');
    return id;
  }

  @override
  int addTorrentFile(String path) {
    calls.add('addTorrentFile:$path');
    final int id = _nextTorrent++;
    torrentMap[id] = TorrentStatus(id: id, name: 'File torrent $id');
    return id;
  }

  @override
  List<TorrentFileEntry> files(int torrentId) => fileMap[torrentId] ?? const <TorrentFileEntry>[];

  @override
  void setFilePriority(int torrentId, int fileIndex, TorrentFilePriority priority) {
    calls.add('setFilePriority:$torrentId:$fileIndex:${priority.name}');
  }

  @override
  String? fileSavePath(int torrentId, int fileIndex) => null;

  @override
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1}) {
    calls.add('startStream:$torrentId:$fileIndex');
    final int id = _nextStream++;
    final TorrentStreamStatus status = TorrentStreamStatus(
      streamId: id,
      torrentId: torrentId,
      fileIndex: fileIndex,
      url: 'http://127.0.0.1:9000/stream/$id',
    );
    streamMap[id] = status;
    return status;
  }

  @override
  void seekStream(int streamId, int bytePosition) {
    calls.add('seekStream:$streamId:$bytePosition');
  }

  @override
  void stopStream(int streamId) {
    calls.add('stopStream:$streamId');
    streamMap.remove(streamId);
  }

  @override
  void pause(int torrentId) {
    calls.add('pause:$torrentId');
  }

  @override
  void resume(int torrentId) {
    calls.add('resume:$torrentId');
  }

  @override
  void remove(int torrentId) {
    calls.add('remove:$torrentId');
    torrentMap.remove(torrentId);
  }
}
