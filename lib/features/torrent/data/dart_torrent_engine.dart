import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/data/torrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_http_bridge.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:b_encode_decode/b_encode_decode.dart';
import 'package:dtorrent_task_v2/dtorrent_task_v2.dart';
import 'package:events_emitter2/events_emitter2.dart';
import 'package:path_provider/path_provider.dart';

/// Pure-Dart [TorrentEngine] backed by `dtorrent_task_v2` and a loopback-only
/// [TorrentHttpBridge] for MediaKit streaming.
class DartTorrentEngine implements TorrentEngine {
  DartTorrentEngine({
    String? saveDirectoryPath,
    TorrentHttpBridge? httpBridge,
    this.enableNetworkTrackers = true,
  })  : _saveDirectoryOverride = saveDirectoryPath,
        _bridge = httpBridge ?? TorrentHttpBridge();

  static const Set<String> _videoExtensions = <String>{
    '.mp4',
    '.mkv',
    '.webm',
    '.avi',
    '.mov',
    '.m4v',
    '.ts',
  };

  final String? _saveDirectoryOverride;
  final TorrentHttpBridge _bridge;
  final bool enableNetworkTrackers;

  final StreamController<Map<int, TorrentStatus>> _torrentUpdates =
      StreamController<Map<int, TorrentStatus>>.broadcast();
  final StreamController<Map<int, TorrentStreamStatus>> _streamUpdates =
      StreamController<Map<int, TorrentStreamStatus>>.broadcast();

  final Map<int, _ManagedTorrent> _entries = <int, _ManagedTorrent>{};
  final Map<int, _ManagedStream> _streams = <int, _ManagedStream>{};
  final Map<int, TorrentStatus> _statusSnapshot = <int, TorrentStatus>{};
  final Map<int, TorrentStreamStatus> _streamSnapshot = <int, TorrentStreamStatus>{};

  String? _saveDirPath;
  bool _ready = false;
  bool _disposed = false;
  Future<void>? _initializing;
  Timer? _ticker;
  int _nextTorrentId = 1;
  int _nextStreamId = 1;

  String? get saveDirectoryPath => _saveDirPath;
  TorrentHttpBridge get httpBridge => _bridge;

  @override
  Future<void> ensureInitialized() async {
    if (_disposed) {
      throw StateError('DartTorrentEngine has been disposed.');
    }
    if (_ready) return;
    await (_initializing ??= _init());
  }

  Future<void> _init() async {
    try {
      _saveDirPath ??= await _resolveSaveDir();
      final Directory metaCache = Directory('$_saveDirPath${Platform.pathSeparator}.metadata_cache');
      if (!await metaCache.exists()) {
        await metaCache.create(recursive: true);
      }
      MetadataDownloader.setCacheDirectory(metaCache.path);
      await _bridge.ensureStarted();

      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _ready = true;
    } catch (e) {
      _initializing = null;
      AppLog.error('Failed to initialize DartTorrentEngine', e, null, 'TorrentEngine');
      throw ApiException('Could not start torrent engine: $e');
    }
  }

  Future<String> _resolveSaveDir() async {
    if (_saveDirectoryOverride != null && _saveDirectoryOverride.isNotEmpty) {
      final Directory dir = Directory(_saveDirectoryOverride);
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir.path;
    }
    try {
      if (Platform.isWindows) {
        final String? localAppData = Platform.environment['LOCALAPPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          final Directory dir = Directory('$localAppData\\AniSere\\Torrents');
          if (!await dir.exists()) await dir.create(recursive: true);
          return dir.path;
        }
      }
      final Directory docs = await getApplicationDocumentsDirectory();
      final Directory dir =
          Directory('${docs.path}${Platform.pathSeparator}AniSere${Platform.pathSeparator}Torrents');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir.path;
    } catch (_) {
      final Directory dir =
          Directory('${Directory.systemTemp.path}${Platform.pathSeparator}anisere_torrents');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir.path;
    }
  }

  void _requireReady() {
    if (!_ready || _disposed) {
      throw StateError('The torrent engine is not started.');
    }
  }

  @override
  Stream<Map<int, TorrentStatus>> get torrentUpdates => _torrentUpdates.stream;

  @override
  Stream<Map<int, TorrentStreamStatus>> get streamUpdates => _streamUpdates.stream;

  @override
  Map<int, TorrentStatus> get torrents => Map<int, TorrentStatus>.unmodifiable(_statusSnapshot);

  @override
  Map<int, TorrentStreamStatus> get streams =>
      Map<int, TorrentStreamStatus>.unmodifiable(_streamSnapshot);

  @override
  int addMagnet(String magnet) {
    _requireReady();
    final MagnetLink? parsed = MagnetParser.parse(magnet.trim());
    if (parsed == null) {
      throw const ApiException('Invalid magnet link.');
    }

    final int id = _nextTorrentId++;
    final String dirPath = _torrentDirPath(parsed.infoHashString);
    final String initialName = parsed.displayName?.trim().isNotEmpty == true
        ? parsed.displayName!.trim()
        : 'Torrent ${parsed.infoHashString.substring(0, 8)}';

    final _ManagedTorrent entry = _ManagedTorrent(
      id: id,
      saveDir: dirPath,
      infoHash: parsed.infoHashString,
      magnet: parsed,
    );
    _entries[id] = entry;
    _statusSnapshot[id] = TorrentStatus(
      id: id,
      name: initialName,
      stateLabel: 'Fetching metadata',
      hasMetadata: false,
      savePath: dirPath,
      infoHash: parsed.infoHashString,
      totalWanted: parsed.exactLength ?? 0,
    );
    _emitTorrents();

    if (enableNetworkTrackers) {
      unawaited(_startMagnetMetadataFetch(entry, magnet.trim(), parsed));
    }
    return id;
  }

  @override
  int addTorrentFile(String path) {
    _requireReady();
    final File file = File(path);
    if (!file.existsSync()) {
      throw ApiException('Torrent file not found: $path');
    }

    final TorrentModel model;
    try {
      final Uint8List bytes = file.readAsBytesSync();
      model = TorrentParser.parseBytes(bytes);
    } catch (e) {
      throw ApiException('Invalid .torrent file: $e');
    }

    final int id = _nextTorrentId++;
    final String dirPath = _torrentDirPath(model.infoHash);
    final _ManagedTorrent entry = _ManagedTorrent(
      id: id,
      saveDir: dirPath,
      infoHash: model.infoHash,
      model: model,
    );
    _entries[id] = entry;
    _initDefaultPriorities(entry, model);

    _statusSnapshot[id] = TorrentStatus(
      id: id,
      name: model.name,
      stateLabel: 'Starting',
      totalWanted: model.totalSize,
      hasMetadata: true,
      savePath: dirPath,
      infoHash: model.infoHash,
    );
    _emitTorrents();

    unawaited(_startTorrentTask(entry, model));
    return id;
  }

  String _torrentDirPath(String infoHash) {
    final String base = _saveDirPath!;
    final String safeHash = infoHash.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final Directory dir = Directory('$base${Platform.pathSeparator}$safeHash');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }

  Future<void> _startMagnetMetadataFetch(
    _ManagedTorrent entry,
    String magnetUri,
    MagnetLink parsed,
  ) async {
    try {
      final MetadataDownloader metadata = MetadataDownloader.fromMagnet(magnetUri);
      entry.metadataDownloader = metadata;
      final EventsListener<MetadataDownloaderEvent> listener = metadata.createListener();
      entry.metadataListener = listener;

      TorrentAnnounceTracker? tracker;
      EventsListener<TorrentAnnounceEvent>? trackerListener;
      StreamSubscription<List<Uri>>? publicTrackerSub;

      void stopDiscovery() {
        publicTrackerSub?.cancel();
        trackerListener?.dispose();
        tracker?.stop(true);
        entry.metadataTracker = null;
      }

      listener
        ..on<MetaDataDownloadProgress>((MetaDataDownloadProgress event) {
          if (_disposed || entry.removed || entry.model != null) return;
          final TorrentStatus? cur = _statusSnapshot[entry.id];
          if (cur != null) {
            _statusSnapshot[entry.id] = cur.copyWith(
              stateLabel: 'Fetching metadata (${event.progress.toStringAsFixed(0)}%)',
            );
            _emitTorrents();
          }
        })
        ..on<MetaDataDownloadFailed>((MetaDataDownloadFailed event) {
          stopDiscovery();
          if (_disposed || entry.removed || entry.model != null) return;
          final TorrentStatus? cur = _statusSnapshot[entry.id];
          if (cur != null) {
            _statusSnapshot[entry.id] = cur.copyWith(
              stateLabel: 'Metadata failed',
              error: event.error,
            );
            _emitTorrents();
          }
        })
        ..on<MetaDataDownloadComplete>((MetaDataDownloadComplete event) async {
          stopDiscovery();
          try {
            await metadata.stop();
          } catch (_) {}
          if (_disposed || entry.removed) return;

          try {
            final Object? infoDecoded = decode(Uint8List.fromList(event.data));
            final Map<String, dynamic> torrentMap = <String, dynamic>{
              'info': infoDecoded,
              if (parsed.trackers.isNotEmpty)
                'announce': parsed.trackers.first.toString(),
              if (parsed.trackers.length > 1)
                'announce-list': <List<String>>[
                  for (final Uri u in parsed.trackers) <String>[u.toString()],
                ],
            };
            final TorrentModel model = TorrentParser.parseFromMap(torrentMap);
            entry.model = model;
            _initDefaultPriorities(entry, model, selectedIndices: parsed.selectedFileIndices);

            final TorrentStatus? cur = _statusSnapshot[entry.id];
            _statusSnapshot[entry.id] = (cur ?? TorrentStatus(id: entry.id, name: model.name)).copyWith(
              name: model.name,
              stateLabel: 'Downloading',
              totalWanted: model.totalSize,
              hasMetadata: true,
              clearError: true,
            );
            _emitTorrents();
            await _startTorrentTask(entry, model);
          } catch (e) {
            AppLog.error('Failed to parse magnet metadata', e, null, 'TorrentEngine');
            final TorrentStatus? cur = _statusSnapshot[entry.id];
            if (cur != null) {
              _statusSnapshot[entry.id] = cur.copyWith(
                stateLabel: 'Error',
                error: 'Could not parse torrent metadata: $e',
              );
              _emitTorrents();
            }
          }
        });

      await metadata.startDownload();

      if (_disposed || entry.removed || entry.model != null) return;

      tracker = TorrentAnnounceTracker(metadata);
      entry.metadataTracker = tracker;
      trackerListener = tracker.createListener();
      trackerListener.on<AnnouncePeerEventEvent>((AnnouncePeerEventEvent event) {
        final peers = event.event?.peers;
        if (peers == null) return;
        for (final CompactAddress peer in peers) {
          metadata.addNewPeerAddress(peer, PeerSource.tracker);
        }
      });

      final Uint8List infoHashBytes = parsed.infoHash;
      for (final Uri tr in parsed.trackers) {
        tracker.runTracker(tr, infoHashBytes);
      }
      publicTrackerSub = findPublicTrackers().listen((List<Uri> urls) {
        if (_disposed || entry.removed || entry.model != null) return;
        for (final Uri tr in urls.take(8)) {
          tracker?.runTracker(tr, infoHashBytes);
        }
      });
    } catch (e) {
      AppLog.error('Magnet metadata fetch failed', e, null, 'TorrentEngine');
      final TorrentStatus? cur = _statusSnapshot[entry.id];
      if (cur != null && !_disposed && !entry.removed) {
        _statusSnapshot[entry.id] = cur.copyWith(
          stateLabel: 'Error',
          error: 'Metadata fetch failed: $e',
        );
        _emitTorrents();
      }
    }
  }

  void _initDefaultPriorities(
    _ManagedTorrent entry,
    TorrentModel model, {
    List<int>? selectedIndices,
  }) {
    for (int i = 0; i < model.files.length; i++) {
      final TorrentFileModel f = model.files[i];
      if (f.isPaddingFile) continue;
      if (selectedIndices != null && selectedIndices.isNotEmpty) {
        entry.priorities[i] =
            selectedIndices.contains(i) ? TorrentFilePriority.normal : TorrentFilePriority.skip;
      } else {
        entry.priorities[i] = TorrentFilePriority.normal;
      }
    }
  }

  Future<void> _startTorrentTask(_ManagedTorrent entry, TorrentModel model) async {
    if (_disposed || entry.removed) return;
    try {
      final List<Uri>? webSeeds =
          entry.magnet?.webSeeds.isNotEmpty == true ? entry.magnet!.webSeeds : null;
      final List<Uri>? acceptableSources =
          entry.magnet?.acceptableSources.isNotEmpty == true
              ? entry.magnet!.acceptableSources
              : null;

      final TorrentTask task = TorrentTask.newTask(
        model,
        entry.saveDir,
        false,
        webSeeds,
        acceptableSources,
        SequentialConfig.forVideoStreaming(),
      );
      entry.task = task;

      final EventsListener<TaskEvent> listener = task.createListener();
      entry.taskListener = listener;
      listener
        ..on<TaskCompleted>((TaskCompleted _) {
          if (_disposed || entry.removed) return;
          _updateTorrentStatus(entry, finished: true);
          _emitTorrents();
        })
        ..on<TaskStopped>((TaskStopped _) {
          if (_disposed || entry.removed) return;
          _updateTorrentStatus(entry);
          _emitTorrents();
        })
        ..on<StateFileUpdated>((StateFileUpdated _) {
          if (_disposed || entry.removed) return;
          _updateTorrentStatus(entry);
          _emitTorrents();
        });

      await task.start();
      if (_disposed || entry.removed) {
        await task.stop();
        return;
      }
      entry.taskStarted = true;
      if (entry.pendingStreamFile != null) {
        unawaited(task.startStreaming());
        task.setPlaybackPosition(entry.pendingStreamFile!.offset);
        _prioritizeInitialPieces(task, entry.pendingStreamFile!);
      }

      // Apply user-configured file priorities.
      entry.priorities.forEach((int idx, TorrentFilePriority p) {
        task.setFilePriority(idx, _toPackagePriority(p));
      });

      if (entry.pausedBeforeStart) {
        task.pause();
      } else if (enableNetworkTrackers && model.announces.isEmpty) {
        // Bootstrap public trackers when a magnet/torrent had no embedded trackers.
        entry.publicTrackerSub = findPublicTrackers().listen((List<Uri> urls) {
          if (_disposed || entry.removed) return;
          for (final Uri tr in urls.take(6)) {
            task.startAnnounceUrl(tr, model.truncatedInfoHash);
          }
        });
      }

      _updateTorrentStatus(entry);
      _emitTorrents();
    } catch (e) {
      AppLog.error('Failed to start torrent task', e, null, 'TorrentEngine');
      final TorrentStatus? cur = _statusSnapshot[entry.id];
      if (cur != null && !_disposed && !entry.removed) {
        _statusSnapshot[entry.id] = cur.copyWith(
          stateLabel: 'Error',
          error: 'Could not start torrent task: $e',
        );
        _emitTorrents();
      }
    }
  }

  FilePriority _toPackagePriority(TorrentFilePriority p) {
    switch (p) {
      case TorrentFilePriority.skip:
        return FilePriority.skip;
      case TorrentFilePriority.low:
        return FilePriority.low;
      case TorrentFilePriority.normal:
        return FilePriority.normal;
      case TorrentFilePriority.high:
        return FilePriority.high;
    }
  }

  bool _isStreamableName(String name) {
    final String lower = name.toLowerCase();
    for (final String ext in _videoExtensions) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  @override
  List<TorrentFileEntry> files(int torrentId) {
    final _ManagedTorrent? entry = _entries[torrentId];
    final TorrentModel? model = entry?.model;
    if (entry == null || model == null) return const <TorrentFileEntry>[];

    final List<TorrentFileEntry> result = <TorrentFileEntry>[];
    for (int i = 0; i < model.files.length; i++) {
      final TorrentFileModel f = model.files[i];
      if (f.isPaddingFile) continue;

      int downloaded = 0;
      final String fullPath = '${entry.saveDir}${Platform.pathSeparator}${f.path}';
      final File diskFile = File(fullPath);
      if (entry.task?.fileManager != null) {
        downloaded = _estimateFileDownloaded(entry.task!, f);
      } else if (diskFile.existsSync()) {
        downloaded = diskFile.lengthSync().clamp(0, f.length);
      }

      result.add(
        TorrentFileEntry(
          index: i,
          name: f.path,
          size: f.length,
          isStreamable: _isStreamableName(f.name),
          priority: entry.priorities[i] ?? TorrentFilePriority.normal,
          downloadedBytes: downloaded,
          path: fullPath,
        ),
      );
    }
    return result;
  }

  int _estimateFileDownloaded(TorrentTask task, TorrentFileModel file) {
    final DownloadFileManager? fm = task.fileManager;
    final int pieceLength = task.metaInfo.pieceLength;
    if (fm == null || pieceLength <= 0 || file.length <= 0) return 0;
    final int firstPiece = file.offset ~/ pieceLength;
    final int lastPiece = (file.end - 1) ~/ pieceLength;
    int bytes = 0;
    for (int p = firstPiece; p <= lastPiece; p++) {
      if (p < fm.piecesNumber && fm.localHave(p)) {
        final int pStart = math.max(file.offset, p * pieceLength);
        final int pEnd = math.min(file.end, (p + 1) * pieceLength);
        if (pEnd > pStart) {
          bytes += (pEnd - pStart);
        }
      }
    }
    return bytes.clamp(0, file.length);
  }

  @override
  void setFilePriority(int torrentId, int fileIndex, TorrentFilePriority priority) {
    final _ManagedTorrent? entry = _entries[torrentId];
    if (entry == null) return;
    entry.priorities[fileIndex] = priority;
    entry.task?.setFilePriority(fileIndex, _toPackagePriority(priority));
    _updateTorrentStatus(entry);
    _emitTorrents();
  }

  @override
  String? fileSavePath(int torrentId, int fileIndex) {
    final _ManagedTorrent? entry = _entries[torrentId];
    final TorrentModel? model = entry?.model;
    if (entry == null || model == null || fileIndex < 0 || fileIndex >= model.files.length) {
      return null;
    }
    return '${entry.saveDir}${Platform.pathSeparator}${model.files[fileIndex].path}';
  }

  @override
  TorrentStreamStatus startStream(int torrentId, {int fileIndex = -1}) {
    _requireReady();
    final _ManagedTorrent? entry = _entries[torrentId];
    final TorrentModel? model = entry?.model;
    if (entry == null || model == null) {
      throw const ApiException('Torrent metadata is not available yet.');
    }

    int targetIndex = fileIndex;
    if (targetIndex < 0) {
      int bestSize = -1;
      for (int i = 0; i < model.files.length; i++) {
        final TorrentFileModel f = model.files[i];
        if (!f.isPaddingFile && _isStreamableName(f.name) && f.length > bestSize) {
          bestSize = f.length;
          targetIndex = i;
        }
      }
      if (targetIndex < 0 && model.files.isNotEmpty) {
        targetIndex = 0;
      }
    }

    if (targetIndex < 0 || targetIndex >= model.files.length) {
      throw const ApiException('No playable file found in this torrent.');
    }

    final TorrentFileModel targetFile = model.files[targetIndex];
    setFilePriority(torrentId, targetIndex, TorrentFilePriority.high);

    entry.pendingStreamFile = targetFile;
    final TorrentTask? task = entry.task;
    if (task != null && entry.taskStarted) {
      if (task.state == TaskState.paused) {
        task.resume();
      }
      unawaited(task.startStreaming());
      task.setPlaybackPosition(targetFile.offset);
      _prioritizeInitialPieces(task, targetFile);
    }

    final int streamId = _nextStreamId++;
    final _TaskByteSource byteSource = _TaskByteSource(
      entry: entry,
      fileModel: targetFile,
      onSeekBytes: (int fileByteOffset) {
        final TorrentTask? t = entry.task;
        if (t != null) {
          t.setPlaybackPosition(targetFile.offset + fileByteOffset);
          _prioritizePiecesAt(t, targetFile.offset + fileByteOffset);
        }
      },
    );

    final String url = _bridge.registerStream(streamId, byteSource);
    final _ManagedStream managed = _ManagedStream(
      streamId: streamId,
      torrentId: torrentId,
      fileIndex: targetIndex,
      fileModel: targetFile,
      entry: entry,
      url: url,
    );
    _streams[streamId] = managed;
    _updateStreamStatus(managed);
    _emitStreams();
    return _streamSnapshot[streamId]!;
  }

  void _prioritizeInitialPieces(TorrentTask task, TorrentFileModel file) {
    _prioritizePiecesAt(task, file.offset);
    // Also prioritize the final piece(s) for MP4 moov atoms located at file end.
    final int pieceLength = task.metaInfo.pieceLength;
    if (pieceLength > 0 && file.length > pieceLength) {
      final int tailStart = math.max(file.offset, file.end - pieceLength * 2);
      _prioritizePiecesAt(task, tailStart);
    }
  }

  void _prioritizePiecesAt(TorrentTask task, int globalByteOffset) {
    final PieceManager? pm = task.pieceManager;
    final int pieceLength = task.metaInfo.pieceLength;
    if (pm == null || pieceLength <= 0) return;
    final int startPiece = globalByteOffset ~/ pieceLength;
    final int totalPieces = task.metaInfo.pieces?.length ?? (task.metaInfo.totalSize ~/ pieceLength + 1);
    final Set<int> prioritySet = <int>{
      for (int p = startPiece; p < math.min(totalPieces, startPiece + 8); p++) p,
    };
    if (prioritySet.isNotEmpty) {
      pm.pieceSelector.setPriorityPieces(prioritySet);
    }
  }

  @override
  void seekStream(int streamId, int bytePosition) {
    final _ManagedStream? stream = _streams[streamId];
    final TorrentTask? task = stream?.entry.task;
    if (stream == null || task == null || !stream.entry.taskStarted) return;
    final int clamped = bytePosition.clamp(0, math.max(0, stream.fileModel.length - 1));
    final int globalPos = stream.fileModel.offset + clamped;
    task.setPlaybackPosition(globalPos);
    _prioritizePiecesAt(task, globalPos);
  }

  @override
  void stopStream(int streamId) {
    final _ManagedStream? stream = _streams.remove(streamId);
    if (stream != null) {
      _bridge.unregisterStream(streamId);
      _streamSnapshot.remove(streamId);
      _emitStreams();
    }
  }

  @override
  void pause(int torrentId) {
    final _ManagedTorrent? entry = _entries[torrentId];
    if (entry == null) return;
    entry.pausedBeforeStart = true;
    entry.task?.pause();
    _updateTorrentStatus(entry, forcedPaused: true);
    _emitTorrents();
  }

  @override
  void resume(int torrentId) {
    final _ManagedTorrent? entry = _entries[torrentId];
    if (entry == null) return;
    entry.pausedBeforeStart = false;
    entry.task?.resume();
    _updateTorrentStatus(entry, forcedPaused: false);
    _emitTorrents();
  }

  @override
  void remove(int torrentId) {
    final _ManagedTorrent? entry = _entries.remove(torrentId);
    if (entry == null) return;
    entry.removed = true;

    final List<int> activeStreams = _streams.values
        .where((_ManagedStream s) => s.torrentId == torrentId)
        .map((_ManagedStream s) => s.streamId)
        .toList();
    for (final int sid in activeStreams) {
      stopStream(sid);
    }

    unawaited(_cleanupEntry(entry));
    _statusSnapshot.remove(torrentId);
    _emitTorrents();
  }

  Future<void> _cleanupEntry(_ManagedTorrent entry) async {
    try {
      await entry.publicTrackerSub?.cancel();
      entry.metadataListener?.dispose();
      entry.metadataTracker?.stop(true);
      await entry.metadataDownloader?.stop();
      entry.taskListener?.dispose();
      await entry.task?.stop();
      await entry.task?.dispose();
    } catch (_) {}

    try {
      final Directory dir = Directory(entry.saveDir);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      AppLog.warning('Could not delete torrent directory ${entry.saveDir}: $e', 'TorrentEngine');
    }
  }

  void _tick() {
    if (_disposed || !_ready) return;
    if (_entries.isNotEmpty) {
      for (final _ManagedTorrent entry in _entries.values) {
        _updateTorrentStatus(entry);
      }
      _emitTorrents();
    }
    if (_streams.isNotEmpty) {
      for (final _ManagedStream stream in _streams.values) {
        _updateStreamStatus(stream);
      }
      _emitStreams();
    }
  }

  void _updateTorrentStatus(
    _ManagedTorrent entry, {
    bool? forcedPaused,
    bool finished = false,
  }) {
    final TorrentStatus? prev = _statusSnapshot[entry.id];
    final TorrentModel? model = entry.model;
    final TorrentTask? task = entry.task;
    if (model == null || task == null) {
      if (forcedPaused != null && prev != null) {
        _statusSnapshot[entry.id] = prev.copyWith(
          isPaused: forcedPaused,
          stateLabel: forcedPaused ? 'Paused' : 'Fetching metadata',
        );
      }
      return;
    }

    final bool isPaused = forcedPaused ?? (task.state == TaskState.paused);
    final int totalWanted = model.totalSize;
    final int done = (task.downloaded ?? 0).clamp(0, totalWanted > 0 ? totalWanted : 1 << 60);
    final double progress = task.progress.clamp(0.0, 1.0);
    final bool isDone = finished || progress >= 1.0 || (task.fileManager?.isAllComplete ?? false);
    final int dlRate = (task.currentDownloadSpeed * 1000).round().clamp(0, 1 << 50);
    final int ulRate = (task.uploadSpeed * 1000).round().clamp(0, 1 << 50);

    final String label = isDone
        ? 'Completed'
        : (isPaused ? 'Paused' : 'Downloading');

    _statusSnapshot[entry.id] = (prev ?? TorrentStatus(id: entry.id, name: model.name)).copyWith(
      name: model.name,
      stateLabel: label,
      progress: isDone ? 1.0 : progress,
      downloadRate: isPaused ? 0 : dlRate,
      uploadRate: isPaused ? 0 : ulRate,
      totalDone: isDone && totalWanted > 0 ? totalWanted : done,
      totalWanted: totalWanted,
      peers: task.connectedPeersNumber,
      seeds: task.seederNumber,
      isPaused: isPaused,
      isFinished: isDone,
      hasMetadata: true,
    );
  }

  void _updateStreamStatus(_ManagedStream stream) {
    final _ManagedTorrent entry = stream.entry;
    final TorrentTask? task = entry.task;
    final TorrentFileModel file = stream.fileModel;

    double bufferFraction = 0.0;
    bool ready = false;

    if (task == null || file.length <= 0) {
      bufferFraction = 0.0;
    } else if (task.fileManager?.isAllComplete == true) {
      bufferFraction = 1.0;
      ready = true;
    } else {
      final DownloadFileManager? fm = task.fileManager;
      final int pieceLength = task.metaInfo.pieceLength;
      if (fm != null && pieceLength > 0) {
        final int criticalBytes = math.min(file.length, math.max(pieceLength, 512 * 1024));
        final int firstPiece = file.offset ~/ pieceLength;
        final int neededEndByte = file.offset + criticalBytes - 1;
        final int lastNeededPiece = math.min(
          (file.end - 1) ~/ pieceLength,
          neededEndByte ~/ pieceLength,
        );
        int haveCount = 0;
        final int totalNeeded = math.max(1, lastNeededPiece - firstPiece + 1);
        for (int p = firstPiece; p <= lastNeededPiece; p++) {
          if (p < fm.piecesNumber && fm.localHave(p)) {
            haveCount++;
          }
        }
        bufferFraction = (haveCount / totalNeeded).clamp(0.0, 1.0);
        ready = haveCount == totalNeeded;
      }
    }

    final int dlRate = task != null ? (task.currentDownloadSpeed * 1000).round() : 0;
    final int peers = task?.connectedPeersNumber ?? 0;

    _streamSnapshot[stream.streamId] = TorrentStreamStatus(
      streamId: stream.streamId,
      torrentId: stream.torrentId,
      fileIndex: stream.fileIndex,
      url: stream.url,
      isReady: ready,
      bufferFraction: bufferFraction,
      downloadRate: dlRate,
      peers: peers,
    );
  }

  void _emitTorrents() {
    if (!_disposed && !_torrentUpdates.isClosed) {
      _torrentUpdates.add(Map<int, TorrentStatus>.unmodifiable(_statusSnapshot));
    }
  }

  void _emitStreams() {
    if (!_disposed && !_streamUpdates.isClosed) {
      _streamUpdates.add(Map<int, TorrentStreamStatus>.unmodifiable(_streamSnapshot));
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();

    for (final int sid in _streams.keys.toList()) {
      _bridge.unregisterStream(sid);
    }
    _streams.clear();
    _streamSnapshot.clear();

    for (final _ManagedTorrent entry in _entries.values.toList()) {
      entry.removed = true;
      try {
        await entry.publicTrackerSub?.cancel();
        entry.metadataListener?.dispose();
        entry.metadataTracker?.stop(true);
        await entry.metadataDownloader?.stop();
        entry.taskListener?.dispose();
        await entry.task?.stop();
        await entry.task?.dispose();
      } catch (_) {}
    }
    _entries.clear();
    _statusSnapshot.clear();

    await _bridge.dispose();
    await _torrentUpdates.close();
    await _streamUpdates.close();
  }
}

class _ManagedTorrent {
  _ManagedTorrent({
    required this.id,
    required this.saveDir,
    required this.infoHash,
    this.magnet,
    this.model,
  });

  final int id;
  final String saveDir;
  final String infoHash;
  final MagnetLink? magnet;
  TorrentModel? model;
  TorrentTask? task;
  EventsListener<TaskEvent>? taskListener;
  MetadataDownloader? metadataDownloader;
  EventsListener<MetadataDownloaderEvent>? metadataListener;
  TorrentAnnounceTracker? metadataTracker;
  StreamSubscription<List<Uri>>? publicTrackerSub;
  final Map<int, TorrentFilePriority> priorities = <int, TorrentFilePriority>{};
  bool pausedBeforeStart = false;
  bool taskStarted = false;
  bool removed = false;
  TorrentFileModel? pendingStreamFile;
}

class _ManagedStream {
  _ManagedStream({
    required this.streamId,
    required this.torrentId,
    required this.fileIndex,
    required this.fileModel,
    required this.entry,
    required this.url,
  });

  final int streamId;
  final int torrentId;
  final int fileIndex;
  final TorrentFileModel fileModel;
  final _ManagedTorrent entry;
  final String url;
}

class _TaskByteSource implements TorrentByteSource {
  _TaskByteSource({
    required this.entry,
    required this.fileModel,
    required this.onSeekBytes,
  });

  final _ManagedTorrent entry;
  final TorrentFileModel fileModel;
  final void Function(int fileByteOffset) onSeekBytes;

  @override
  String get fileName => fileModel.name;

  @override
  int get totalLength => fileModel.length;

  @override
  void onSeek(int byteOffset) {
    onSeekBytes(byteOffset);
  }

  @override
  Future<List<int>?> readRange(
    int offset,
    int length, {
    required bool Function() isCancelled,
  }) async {
    final TorrentTask? task = entry.task;
    if (task == null || entry.removed) return null;

    final int pieceLength = task.metaInfo.pieceLength;
    final int globalStart = fileModel.offset + offset;
    final int globalEnd = globalStart + length - 1;
    final int startPiece = pieceLength > 0 ? globalStart ~/ pieceLength : 0;
    final int endPiece = pieceLength > 0 ? globalEnd ~/ pieceLength : 0;

    while (!isCancelled() && !entry.removed) {
      final DownloadFileManager? fm = task.fileManager;
      if (fm == null) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        continue;
      }

      bool allPiecesReady = true;
      for (int p = startPiece; p <= endPiece; p++) {
        if (p < fm.piecesNumber && !fm.localHave(p)) {
          allPiecesReady = false;
          break;
        }
      }

      if (allPiecesReady) {
        final String diskPath =
            '${entry.saveDir}${Platform.pathSeparator}${fileModel.path}';
        final File diskFile = File(diskPath);
        if (diskFile.existsSync()) {
          final RandomAccessFile raf = await diskFile.open(mode: FileMode.read);
          try {
            await raf.setPosition(offset);
            final Uint8List data = await raf.read(length);
            if (data.isNotEmpty) return data;
          } finally {
            await raf.close();
          }
        }
        // Fallback: read directly through dtorrent_task_v2's DownloadFile buffer
        for (final dynamic df in fm.files) {
          if (df.originalFileName == fileModel.name) {
            return await (df.requestRead(offset, length) as Future<List<int>>);
          }
        }
      }

      if (entry.taskStarted) {
        task.setPlaybackPosition(globalStart);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    return null;
  }
}
