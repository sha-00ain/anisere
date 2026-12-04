import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';

/// Placeholder engine kept for reference/tests if native `libtorrent_flutter` is unavailable.
/// Active production builds use [DartTorrentEngine] (`lib/features/torrent/data/dart_torrent_engine.dart`).
class LibtorrentEngine implements TorrentEngine {
  static const String unavailableMessage = 'Torrent support is not included in this build yet.';

  @override
  Future<void> ensureInitialized() async {
    throw const ApiException(unavailableMessage);
  }

  @override
  Stream<Map<int, TorrentStatus>> get torrentUpdates => Stream<Map<int, TorrentStatus>>.empty();

  @override
  Stream<Map<int, TorrentStreamStatus>> get streamUpdates =>
      Stream<Map<int, TorrentStreamStatus>>.empty();

  @override
  Map<int, TorrentStatus> get torrents => const <int, TorrentStatus>{};

  @override
  Map<int, TorrentStreamStatus> get streams => const <int, TorrentStreamStatus>{};

  @override
  int addMagnet(String magnet) => throw StateError(unavailableMessage);

  @override
  int addTorrentFile(String path) => throw StateError(unavailableMessage);

  @override
  List<TorrentFileEntry> files(int torrentId) => const <TorrentFileEntry>[];

  @override
  void setFilePriority(int torrentId, int fileIndex, TorrentFilePriority priority) {}

  @override
  String? fileSavePath(int torrentId, int fileIndex) => null;

  @override
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1}) {
    throw StateError(unavailableMessage);
  }

  @override
  void seekStream(int streamId, int bytePosition) {}

  @override
  void stopStream(int streamId) {}

  @override
  void pause(int torrentId) {}

  @override
  void resume(int torrentId) {}

  @override
  void remove(int torrentId) {}

  Future<void> dispose() async {}
}
