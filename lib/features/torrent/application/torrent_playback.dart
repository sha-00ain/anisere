import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/utils/natural_compare.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';

/// Steps between adding a torrent and handing a stream URL to the player.
class TorrentPlayback {
  TorrentPlayback(this.engine, {this.pollInterval = const Duration(milliseconds: 500)});

  final TorrentEngine engine;
  final Duration pollInterval;

  /// Waits until the file list of [torrentId] is known.
  Future<void> waitForMetadata(
    int torrentId, {
    Duration timeout = const Duration(seconds: 90),
    void Function(TorrentStatus status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final Stopwatch watch = Stopwatch()..start();
    while (true) {
      if (isCancelled?.call() ?? false) {
        throw const ApiException('Cancelled.');
      }
      final TorrentStatus? status = engine.torrents[torrentId];
      if (status != null) {
        onStatus?.call(status);
        final String? error = status.error;
        if (error != null) {
          throw ApiException(error);
        }
        if (status.hasMetadata) {
          return;
        }
      }
      if (watch.elapsed > timeout) {
        throw const ApiException(
          'No torrent info received. There may be no peers. Try another link.',
        );
      }
      await Future<void>.delayed(pollInterval);
    }
  }

  /// Video files of the torrent in natural order (episode 2 before 10).
  List<TorrentFileEntry> playableFiles(int torrentId) {
    return engine.files(torrentId).where((TorrentFileEntry file) => file.isStreamable).toList()
      ..sort((TorrentFileEntry a, TorrentFileEntry b) => naturalCompare(a.name, b.name));
  }

  TorrentStreamStatus start(int torrentId, int fileIndex) {
    return engine.startStream(torrentId, fileIndex: fileIndex);
  }

  /// Waits until the local stream URL can be played.
  Future<TorrentStreamStatus> waitUntilReady(
    int streamId, {
    Duration timeout = const Duration(seconds: 120),
    void Function(TorrentStreamStatus status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final Stopwatch watch = Stopwatch()..start();
    while (true) {
      if (isCancelled?.call() ?? false) {
        throw const ApiException('Cancelled.');
      }
      final TorrentStreamStatus? status = engine.streams[streamId];
      if (status != null) {
        onStatus?.call(status);
        if (status.isReady) {
          return status;
        }
      }
      if (watch.elapsed > timeout) {
        throw const ApiException(
          'The stream did not start in time. Too few peers or a slow connection.',
        );
      }
      await Future<void>.delayed(pollInterval);
    }
  }
}
