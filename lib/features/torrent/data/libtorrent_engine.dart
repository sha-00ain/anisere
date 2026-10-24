import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';

/// Placeholder engine used while the native `libtorrent_flutter` package is not part of the
/// build (its prebuilt binaries could not be downloaded in CI). Adding a torrent shows a clear
/// message instead of crashing. To switch the real engine on, see `docs/TORRENT_ENGINE.md`.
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
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1}) {
    throw StateError(unavailableMessage);
  }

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
