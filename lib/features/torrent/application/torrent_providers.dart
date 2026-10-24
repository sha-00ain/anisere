import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/torrent/application/torrent_playback.dart';
import 'package:anisere/features/torrent/data/libtorrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_file_fetcher.dart';
import 'package:anisere/features/torrent/domain/torrent_input.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

final Provider<TorrentEngine> torrentEngineProvider = Provider<TorrentEngine>((Ref ref) {
  final LibtorrentEngine engine = LibtorrentEngine();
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

/// The list of torrents with pause, resume and remove.
class TorrentsNotifier extends Notifier<List<TorrentStatus>> {
  @override
  List<TorrentStatus> build() {
    final TorrentEngine engine = ref.watch(torrentEngineProvider);
    final StreamSubscription<Map<int, TorrentStatus>> subscription =
        engine.torrentUpdates.listen((Map<int, TorrentStatus> updates) {
      state = _sorted(updates.values);
    });
    ref.onDispose(subscription.cancel);
    return _sorted(engine.torrents.values);
  }

  static List<TorrentStatus> _sorted(Iterable<TorrentStatus> values) {
    return values.toList()..sort((TorrentStatus a, TorrentStatus b) => a.id.compareTo(b.id));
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

  void pause(int id) => ref.read(torrentEngineProvider).pause(id);

  void resume(int id) => ref.read(torrentEngineProvider).resume(id);

  /// Removes the torrent and deletes its downloaded files.
  void remove(int id) {
    ref.read(torrentEngineProvider).remove(id);
    state = <TorrentStatus>[
      for (final TorrentStatus torrent in state)
        if (torrent.id != id) torrent,
    ];
  }
}

final NotifierProvider<TorrentsNotifier, List<TorrentStatus>> torrentsProvider =
    NotifierProvider<TorrentsNotifier, List<TorrentStatus>>(TorrentsNotifier.new);
