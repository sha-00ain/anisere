import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/downloads/application/download_providers.dart';
import 'package:anisere/features/downloads/data/download_manager.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/torrent/application/torrent_playback.dart';
import 'package:anisere/features/torrent/data/dart_torrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_file_fetcher.dart';
import 'package:anisere/features/torrent/domain/torrent_input.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

final Provider<TorrentEngine> torrentEngineProvider = Provider<TorrentEngine>((Ref ref) {
  final DartTorrentEngine engine = DartTorrentEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

/// Downloads a .torrent link to a temporary file. Overridden in tests.
final Provider<Future<String> Function(Uri uri)> torrentFileFetcherProvider =
    Provider<Future<String> Function(Uri uri)>((Ref ref) {
  final http.Client client = ref.watch(httpClientProvider);
  return (Uri uri) => downloadTorrentFile(client, uri);
});

final Provider<TorrentPlayback> torrentPlaybackProvider = Provider<TorrentPlayback>((Ref ref) {
  return TorrentPlayback(ref.watch(torrentEngineProvider));
});

/// The list of torrents with pause, resume, file priority, DownloadManager sync, and remove.
class TorrentsNotifier extends Notifier<List<TorrentStatus>> {
  @override
  List<TorrentStatus> build() {
    final TorrentEngine engine = ref.watch(torrentEngineProvider);
    final StreamSubscription<Map<int, TorrentStatus>> subscription =
        engine.torrentUpdates.listen((Map<int, TorrentStatus> updates) {
      final List<TorrentStatus> sorted = _sorted(updates.values);
      state = sorted;
      _syncToDownloads(engine, sorted);
    });
    ref.onDispose(subscription.cancel);
    return _sorted(engine.torrents.values);
  }

  static List<TorrentStatus> _sorted(Iterable<TorrentStatus> values) {
    return values.toList()..sort((TorrentStatus a, TorrentStatus b) => a.id.compareTo(b.id));
  }

  void _syncToDownloads(TorrentEngine engine, List<TorrentStatus> torrents) {
    final DownloadManager dm = ref.read(downloadManagerProvider);
    for (final TorrentStatus torrent in torrents) {
      if (!torrent.hasMetadata) continue;
      final List<TorrentFileEntry> files = engine.files(torrent.id);
      final List<TorrentFileEntry> streamable =
          files.where((TorrentFileEntry f) => f.isStreamable).toList();
      if (streamable.isEmpty) continue;

      final List<DownloadedSubtitle> subs = <DownloadedSubtitle>[
        for (final TorrentFileEntry sub in files.where((TorrentFileEntry f) => f.isSubtitle))
          if (sub.path != null)
            DownloadedSubtitle(
              url: sub.path!,
              label: sub.name.split('/').last,
              localPath: sub.path,
            ),
      ];

      for (final TorrentFileEntry file in streamable) {
        if (file.priority == TorrentFilePriority.skip) continue;
        final String? savePath = file.path ?? engine.fileSavePath(torrent.id, file.index);
        if (savePath == null || savePath.isEmpty) continue;

        final bool fileDone =
            torrent.isFinished || (file.size > 0 && file.downloadedBytes >= file.size);

        unawaited(
          dm.syncTorrentDownload(
            torrentId: torrent.id,
            fileIndex: file.index,
            title: streamable.length == 1
                ? torrent.name
                : '${torrent.name} • ${file.name.split('/').last}',
            fileName: file.name.split('/').last,
            savePath: savePath,
            totalBytes: file.size,
            downloadedBytes: file.downloadedBytes,
            speedBytesPerSec: torrent.downloadRate,
            isPaused: torrent.isPaused,
            isCompleted: fileDone,
            error: torrent.error,
            subtitles: subs,
          ),
        );
      }
    }
  }

  Future<void> _start(TorrentEngine engine) async {
    try {
      await engine.ensureInitialized();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('The torrent engine could not start on this device.');
    }
  }

  /// Adds a magnet link or a link to a .torrent file. Returns the torrent id.
  Future<int> addSource(String raw) async {
    final TorrentEngine engine = ref.read(torrentEngineProvider);
    final String text = raw.trim();
    final int id;
    switch (classifyTorrentInput(text)) {
      case TorrentInputKind.magnet:
        await _start(engine);
        id = engine.addMagnet(text);
      case TorrentInputKind.torrentUrl:
        final String path = await ref.read(torrentFileFetcherProvider)(Uri.parse(text));
        await _start(engine);
        id = engine.addTorrentFile(path);
      case TorrentInputKind.invalid:
        throw const ApiException('Paste a magnet link or a link to a .torrent file.');
    }
    state = _sorted(engine.torrents.values);
    return id;
  }

  /// Adds a local `.torrent` file from disk. Returns the torrent id.
  Future<int> addLocalTorrentFile(String filePath) async {
    final TorrentEngine engine = ref.read(torrentEngineProvider);
    final String clean = filePath.trim().replaceAll('"', '');
    if (clean.isEmpty) {
      throw const ApiException('Enter the path to a .torrent file.');
    }
    await _start(engine);
    final int id = engine.addTorrentFile(clean);
    state = _sorted(engine.torrents.values);
    return id;
  }

  void setFilePriority(int id, int fileIndex, TorrentFilePriority priority) {
    ref.read(torrentEngineProvider).setFilePriority(id, fileIndex, priority);
  }

  void pause(int id) => ref.read(torrentEngineProvider).pause(id);

  void resume(int id) => ref.read(torrentEngineProvider).resume(id);

  /// Removes the torrent and deletes its downloaded files.
  void remove(int id) {
    final TorrentEngine engine = ref.read(torrentEngineProvider);
    final List<TorrentFileEntry> files = engine.files(id);
    engine.remove(id);
    state = <TorrentStatus>[
      for (final TorrentStatus torrent in state)
        if (torrent.id != id) torrent,
    ];
    final DownloadManager dm = ref.read(downloadManagerProvider);
    for (final TorrentFileEntry f in files) {
      unawaited(dm.remove('torrent_${id}_${f.index}', deleteFile: false));
    }
  }
}

final NotifierProvider<TorrentsNotifier, List<TorrentStatus>> torrentsProvider =
    NotifierProvider<TorrentsNotifier, List<TorrentStatus>>(TorrentsNotifier.new);
