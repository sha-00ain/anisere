import 'package:anisere/features/torrent/domain/torrent_models.dart';

/// What the app needs from a torrent engine. The real one wraps libtorrent;
/// tests use a fake.
abstract class TorrentEngine {
  /// Starts the native engine. Safe to call many times. Throws when it cannot start.
  Future<void> ensureInitialized();

  Stream<Map<int, TorrentStatus>> get torrentUpdates;

  Stream<Map<int, TorrentStreamStatus>> get streamUpdates;

  /// Current snapshot (empty before the engine is started).
  Map<int, TorrentStatus> get torrents;

  Map<int, TorrentStreamStatus> get streams;

  /// Both add methods need [ensureInitialized] to have completed.
  int addMagnet(String magnet);

  int addTorrentFile(String path);

  /// File list; empty until the torrent's metadata is known.
  List<TorrentFileEntry> files(int torrentId);

  /// Starts streaming one file. Pass -1 to let the engine pick the largest video file.
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1});

  void stopStream(int streamId);

  void pause(int torrentId);

  void resume(int torrentId);

  /// Removes the torrent and deletes its downloaded files.
  void remove(int torrentId);
}
