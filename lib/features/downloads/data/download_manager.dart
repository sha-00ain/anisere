import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/features/downloads/data/download_storage.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef HttpClientFactory = HttpClient Function();

/// Full-featured download manager supporting priority queuing, concurrency limits,
/// verified HTTP range resumption, integrity checks, automatic retry with backoff,
/// subtitle downloading, duplicate detection, storage analytics, and torrent sync.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    int maxConcurrentDownloads = 2,
    String? storageDirectoryPath,
    DownloadStorage? storage,
    HttpClientFactory? httpClientFactory,
    Duration Function(int retryAttempt)? retryDelayBuilder,
    this.autoRetry = true,
  })  : _maxConcurrentDownloads = maxConcurrentDownloads.clamp(1, 6),
        _storage = storage ?? DownloadStorage(overrideDirectoryPath: storageDirectoryPath),
        _httpClientFactory = httpClientFactory ?? _defaultHttpClient,
        _retryDelayBuilder = retryDelayBuilder ?? _defaultRetryDelay;

  static const String _prefKey = 'download_tasks_v1';
  static const String _maxConcurrentPrefKey = 'download_max_concurrent_v1';

  final DownloadStorage _storage;
  final HttpClientFactory _httpClientFactory;
  final Duration Function(int retryAttempt) _retryDelayBuilder;
  final bool autoRetry;

  int _maxConcurrentDownloads;
  String? _storageDirectoryPath;
  int _nextQueueOrder = 1;
  bool _initialized = false;
  bool _disposed = false;
  Future<void>? _initFuture;

  final Map<String, DownloadTask> _tasks = <String, DownloadTask>{};
  final Map<String, StreamSubscription<List<int>>> _activeSubscriptions =
      <String, StreamSubscription<List<int>>>{};
  final Map<String, IOSink> _activeSinks = <String, IOSink>{};
  final Map<String, HttpClient> _activeClients = <String, HttpClient>{};
  final Map<String, Timer> _retryTimers = <String, Timer>{};
  final Map<String, int> _lastSecondBytes = <String, int>{};
  final Map<String, DateTime> _lastPersistAt = <String, DateTime>{};
  Timer? _speedTicker;

  static HttpClient _defaultHttpClient() {
    return HttpClient()..connectionTimeout = const Duration(seconds: 20);
  }

  static Duration _defaultRetryDelay(int attempt) {
    final int seconds = 1 << (attempt - 1).clamp(0, 4);
    return Duration(seconds: seconds);
  }

  int get maxConcurrentDownloads => _maxConcurrentDownloads;
  DownloadStorage get storage => _storage;
  String? get currentDirectoryPath => _storageDirectoryPath;

  List<DownloadTask> get tasks => _tasks.values.toList()
    ..sort((DownloadTask a, DownloadTask b) => b.createdAt.compareTo(a.createdAt));

  List<DownloadTask> get activeTasks => tasks
      .where(
        (DownloadTask t) =>
            t.status == DownloadStatus.downloading || t.status == DownloadStatus.pending,
      )
      .toList();

  List<DownloadTask> get pendingTasks => tasks
      .where((DownloadTask t) => t.status == DownloadStatus.pending)
      .toList()
    ..sort(_compareQueueOrder);

  List<DownloadTask> get pausedTasks =>
      tasks.where((DownloadTask t) => t.status == DownloadStatus.paused).toList();

  List<DownloadTask> get completedTasks =>
      tasks.where((DownloadTask t) => t.status == DownloadStatus.completed).toList();

  List<DownloadTask> get failedTasks =>
      tasks.where((DownloadTask t) => t.status == DownloadStatus.failed).toList();

  List<DownloadTask> get historyTasks => tasks
      .where(
        (DownloadTask t) =>
            t.status == DownloadStatus.completed ||
            t.status == DownloadStatus.failed ||
            t.status == DownloadStatus.cancelled,
      )
      .toList();

  static int _compareQueueOrder(DownloadTask a, DownloadTask b) {
    final int p = b.priority.weight.compareTo(a.priority.weight);
    if (p != 0) return p;
    final int q = a.queueOrder.compareTo(b.queueOrder);
    if (q != 0) return q;
    return a.createdAt.compareTo(b.createdAt);
  }

  Future<void> init() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _doInit();
  }

  Future<void> _doInit() async {
    try {
      _storageDirectoryPath = await _storage.resolveDirectoryPath();
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final int? savedConcurrency = prefs.getInt(_maxConcurrentPrefKey);
      if (savedConcurrency != null && savedConcurrency >= 1 && savedConcurrency <= 6) {
        _maxConcurrentDownloads = savedConcurrency;
      }

      final String? raw = prefs.getString(_prefKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final Object? decoded = jsonDecode(raw);
          if (decoded is List<dynamic>) {
            for (final dynamic item in decoded) {
              if (item is Map<String, dynamic>) {
                final DownloadTask task = DownloadTask.fromJson(item);
                _tasks[task.id] = task;
                if (task.queueOrder >= _nextQueueOrder) {
                  _nextQueueOrder = task.queueOrder + 1;
                }
              }
            }
          }
        } catch (e) {
          AppLog.error('Failed to restore download tasks', e, null, 'DownloadManager');
        }
      }

      _initialized = true;
      _startSpeedTicker();
      await verifyCompletedFiles();
      _processQueue();
    } catch (e) {
      AppLog.error('DownloadManager initialization failed', e, null, 'DownloadManager');
      _initialized = true;
    }
  }

  void _startSpeedTicker() {
    _speedTicker?.cancel();
    _speedTicker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_disposed) return;
      bool changed = false;
      for (final String id in _activeSubscriptions.keys.toList()) {
        final DownloadTask? task = _tasks[id];
        if (task != null && task.status == DownloadStatus.downloading) {
          final int lastBytes = _lastSecondBytes[id] ?? task.downloadedBytes;
          final int delta = (task.downloadedBytes - lastBytes).clamp(0, 1000000000);
          _lastSecondBytes[id] = task.downloadedBytes;
          _tasks[id] = task.copyWith(speedBytesPerSec: delta);
          changed = true;
        }
      }
      if (changed) {
        _safeNotify();
      }
    });
  }

  /// Checks if a non-cancelled task with the same [url] already exists and (if completed)
  /// still exists on disk.
  DownloadTask? findDuplicate(String url, {String? quality}) {
    final String normalized = url.trim();
    for (final DownloadTask task in _tasks.values) {
      if (task.url != normalized) continue;
      if (quality != null && task.quality != null && task.quality != quality) continue;
      if (task.status == DownloadStatus.cancelled || task.status == DownloadStatus.failed) {
        continue;
      }
      if (task.status == DownloadStatus.completed && !File(task.savePath).existsSync()) {
        continue;
      }
      return task;
    }
    return null;
  }

  /// Adds a new download task to the queue.
  /// If [allowDuplicate] is false and an active/paused/completed task for the same URL
  /// exists, returns that existing task without creating a duplicate.
  Future<DownloadTask> enqueue({
    required String url,
    required String title,
    String? fileName,
    String? posterUrl,
    Map<String, String> headers = const <String, String>{},
    String? quality,
    String? format,
    DownloadPriority priority = DownloadPriority.normal,
    DownloadSourceType sourceType = DownloadSourceType.http,
    String? mediaId,
    String? mediaType,
    int? seasonNumber,
    int? episodeNumber,
    List<ExternalSubtitle> subtitles = const <ExternalSubtitle>[],
    bool allowDuplicate = false,
  }) async {
    await init();

    if (!allowDuplicate) {
      final DownloadTask? existing = findDuplicate(url, quality: quality);
      if (existing != null) {
        if (existing.isPaused) {
          await resume(existing.id);
          return _tasks[existing.id] ?? existing;
        }
        return existing;
      }
    }

    final String dirPath = _storageDirectoryPath ?? await _storage.resolveDirectoryPath();
    _storageDirectoryPath = dirPath;

    final String ext = _storage.inferExtension(url, format: format);
    final String desiredName = fileName != null && fileName.trim().isNotEmpty
        ? _storage.sanitizeFileName(fileName)
        : _storage.sanitizeFileName(
            quality != null && quality.isNotEmpty ? '${title}_$quality$ext' : '$title$ext',
          );
    final String savePath = _storage.buildUniqueFilePath(dirPath, desiredName);
    final String actualFileName = savePath.split(Platform.pathSeparator).last;
    final String id = '${url.hashCode}_${DateTime.now().microsecondsSinceEpoch}';

    final List<DownloadedSubtitle> trackedSubtitles = <DownloadedSubtitle>[
      for (final ExternalSubtitle sub in subtitles)
        DownloadedSubtitle(url: sub.url, label: sub.label, language: sub.language),
    ];

    final DownloadTask task = DownloadTask(
      id: id,
      url: url.trim(),
      title: title.trim().isEmpty ? 'Untitled' : title.trim(),
      fileName: actualFileName,
      savePath: savePath,
      posterUrl: posterUrl,
      createdAt: DateTime.now(),
      headers: Map<String, String>.unmodifiable(headers),
      quality: quality,
      format: format,
      priority: priority,
      sourceType: sourceType,
      mediaId: mediaId,
      mediaType: mediaType,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      subtitles: trackedSubtitles,
      status: DownloadStatus.pending,
      queueOrder: _nextQueueOrder++,
    );

    _tasks[id] = task;
    await _persist();
    _safeNotify();
    _processQueue();
    return task;
  }

  /// Registers or updates a torrent-backed download so it appears in Download Manager
  /// and Offline Library alongside HTTP/BDIX downloads.
  Future<DownloadTask> syncTorrentDownload({
    required int torrentId,
    required int fileIndex,
    required String title,
    required String fileName,
    required String savePath,
    required int totalBytes,
    required int downloadedBytes,
    required int speedBytesPerSec,
    required bool isPaused,
    required bool isCompleted,
    String? error,
    String? posterUrl,
    String? mediaId,
    List<DownloadedSubtitle> subtitles = const <DownloadedSubtitle>[],
  }) async {
    await init();
    final String id = 'torrent_${torrentId}_$fileIndex';
    final DownloadTask? existing = _tasks[id];

    final DownloadStatus status;
    if (error != null && error.isNotEmpty) {
      status = DownloadStatus.failed;
    } else if (isCompleted) {
      status = DownloadStatus.completed;
    } else if (isPaused) {
      status = DownloadStatus.paused;
    } else {
      status = DownloadStatus.downloading;
    }

    final DownloadTask updated = (existing ??
            DownloadTask(
              id: id,
              url: 'torrent://$torrentId/$fileIndex',
              title: title,
              fileName: fileName,
              savePath: savePath,
              posterUrl: posterUrl,
              createdAt: DateTime.now(),
              sourceType: DownloadSourceType.torrent,
              torrentId: torrentId,
              torrentFileIndex: fileIndex,
              mediaId: mediaId,
              resumable: true,
              subtitles: subtitles,
            ))
        .copyWith(
      title: title,
      fileName: fileName,
      savePath: savePath,
      totalBytes: totalBytes,
      downloadedBytes: downloadedBytes,
      speedBytesPerSec: speedBytesPerSec,
      status: status,
      error: error,
      clearError: error == null,
      completedAt: isCompleted ? (existing?.completedAt ?? DateTime.now()) : null,
      integrityVerified: isCompleted,
      subtitles: subtitles.isNotEmpty ? subtitles : existing?.subtitles,
    );

    _tasks[id] = updated;
    if (existing == null || existing.status != updated.status || isCompleted) {
      await _persist();
    }
    _safeNotify();
    return updated;
  }

  Future<void> setMaxConcurrentDownloads(int count) async {
    final int clamped = count.clamp(1, 6);
    _maxConcurrentDownloads = clamped;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_maxConcurrentPrefKey, clamped);
    } catch (_) {}
    _safeNotify();
    _processQueue();
  }

  Future<bool> setDownloadDirectory(String? path) async {
    final bool ok = await _storage.setCustomDirectoryPath(path);
    if (ok) {
      _storageDirectoryPath = await _storage.resolveDirectoryPath();
      _safeNotify();
    }
    return ok;
  }

  Future<void> setPriority(String id, DownloadPriority priority) async {
    final DownloadTask? task = _tasks[id];
    if (task == null || task.priority == priority) return;
    _tasks[id] = task.copyWith(priority: priority);
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> moveToFront(String id) async {
    final DownloadTask? task = _tasks[id];
    if (task == null) return;
    int minOrder = _nextQueueOrder;
    for (final DownloadTask t in _tasks.values) {
      if (t.isPending && t.queueOrder < minOrder) {
        minOrder = t.queueOrder;
      }
    }
    _tasks[id] = task.copyWith(
      priority: DownloadPriority.high,
      queueOrder: minOrder - 1,
    );
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> pause(String id) async {
    final DownloadTask? task = _tasks[id];
    if (task == null || (task.status != DownloadStatus.downloading && task.status != DownloadStatus.pending)) {
      return;
    }

    _retryTimers.remove(id)?.cancel();
    await _stopTaskConnection(id);
    final DownloadTask latest = _tasks[id] ?? task;
    _tasks[id] = latest.copyWith(
      status: DownloadStatus.paused,
      speedBytesPerSec: 0,
    );
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> resume(String id) async {
    final DownloadTask? task = _tasks[id];
    if (task == null || task.status == DownloadStatus.downloading || task.status == DownloadStatus.completed) {
      return;
    }

    _retryTimers.remove(id)?.cancel();
    _tasks[id] = task.copyWith(
      status: DownloadStatus.pending,
      clearError: true,
      retryCount: 0,
    );
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> retry(String id) => resume(id);

  Future<void> retryAllFailed() async {
    bool changed = false;
    for (final DownloadTask task in failedTasks) {
      _tasks[task.id] = task.copyWith(
        status: DownloadStatus.pending,
        clearError: true,
        retryCount: 0,
      );
      changed = true;
    }
    if (changed) {
      await _persist();
      _safeNotify();
      _processQueue();
    }
  }

  Future<void> cancel(String id) async {
    final DownloadTask? task = _tasks[id];
    if (task == null) return;

    _retryTimers.remove(id)?.cancel();
    await _stopTaskConnection(id);
    _deletePartFile(task.savePath);
    _deleteSubtitleFiles(task.subtitles);

    final DownloadTask latest = _tasks[id] ?? task;
    _tasks[id] = latest.copyWith(
      status: DownloadStatus.cancelled,
      speedBytesPerSec: 0,
      downloadedBytes: 0,
    );
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> remove(String id, {bool deleteFile = true}) async {
    final DownloadTask? task = _tasks[id];
    if (task == null) return;

    _retryTimers.remove(id)?.cancel();
    await _stopTaskConnection(id);
    if (deleteFile) {
      _deletePartFile(task.savePath);
      _deleteSubtitleFiles(task.subtitles);
      try {
        final File file = File(task.savePath);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {}
    }

    _tasks.remove(id);
    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<void> clearCompleted({bool deleteFiles = false}) async {
    final List<String> ids = completedTasks.map((DownloadTask t) => t.id).toList();
    for (final String id in ids) {
      await remove(id, deleteFile: deleteFiles);
    }
  }

  Future<void> clearFailed() async {
    final List<String> ids = failedTasks.map((DownloadTask t) => t.id).toList();
    for (final String id in ids) {
      await remove(id, deleteFile: true);
    }
  }

  Future<void> clearHistory() async {
    final List<String> ids = _tasks.values
        .where((DownloadTask t) => t.status == DownloadStatus.failed || t.status == DownloadStatus.cancelled)
        .map((DownloadTask t) => t.id)
        .toList();
    for (final String id in ids) {
      await remove(id, deleteFile: true);
    }
  }

  Future<int> cleanOrphanedPartFiles() async {
    final int freed = await _storage.cleanOrphanedPartFiles(_tasks.values.toList());
    _safeNotify();
    return freed;
  }

  Future<DownloadStorageStats> getStorageStats() {
    return _storage.computeStats(_tasks.values.toList());
  }

  /// Checks completed HTTP/BDIX downloads on disk and flags missing files instead of pretending
  /// they are playable.
  Future<void> verifyCompletedFiles() async {
    bool changed = false;
    for (final DownloadTask task in completedTasks) {
      if (task.savePath.isEmpty) continue;
      final File f = File(task.savePath);
      if (!f.existsSync()) {
        _tasks[task.id] = task.copyWith(
          status: DownloadStatus.failed,
          error: 'Downloaded file is missing from disk.',
          integrityVerified: false,
        );
        changed = true;
      }
    }
    if (changed) {
      await _persist();
      _safeNotify();
    }
  }

  Future<void> _stopTaskConnection(String id) async {
    final StreamSubscription<List<int>>? sub = _activeSubscriptions.remove(id);
    await sub?.cancel();
    final IOSink? sink = _activeSinks.remove(id);
    try {
      await sink?.flush();
    } catch (_) {}
    try {
      await sink?.close();
    } catch (_) {}
    final HttpClient? client = _activeClients.remove(id);
    try {
      client?.close(force: true);
    } catch (_) {}
    _lastSecondBytes.remove(id);
    _lastPersistAt.remove(id);
  }

  void _deletePartFile(String savePath) {
    if (savePath.isEmpty) return;
    try {
      final File partFile = File('$savePath.part');
      if (partFile.existsSync()) partFile.deleteSync();
    } catch (_) {}
  }

  void _deleteSubtitleFiles(List<DownloadedSubtitle> subtitles) {
    for (final DownloadedSubtitle sub in subtitles) {
      final String? lp = sub.localPath;
      if (lp == null || lp.isEmpty) continue;
      try {
        final File f = File(lp);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  void _processQueue() {
    if (_disposed) return;
    final int runningCount = _tasks.values
        .where(
          (DownloadTask t) =>
              t.status == DownloadStatus.downloading &&
              t.sourceType != DownloadSourceType.torrent,
        )
        .length;
    final int availableSlots = _maxConcurrentDownloads - runningCount;
    if (availableSlots <= 0) return;

    final List<DownloadTask> nextTasks = _tasks.values
        .where(
          (DownloadTask t) =>
              t.status == DownloadStatus.pending &&
              t.sourceType != DownloadSourceType.torrent,
        )
        .toList()
      ..sort(_compareQueueOrder);

    for (final DownloadTask task in nextTasks.take(availableSlots)) {
      _startDownload(task);
    }
  }

  Future<void> _startDownload(DownloadTask task, {bool allowRangeResetRetry = true}) async {
    final String id = task.id;
    if (_disposed) return;

    final File partFile = File('${task.savePath}.part');
    if (!partFile.parent.existsSync()) {
      partFile.parent.createSync(recursive: true);
    }

    int existingBytes = partFile.existsSync() ? partFile.lengthSync() : 0;

    _tasks[id] = task.copyWith(
      status: DownloadStatus.downloading,
      downloadedBytes: existingBytes,
      speedBytesPerSec: 0,
      clearError: true,
    );
    _safeNotify();

    HttpClient? client;
    try {
      client = _httpClientFactory();
      _activeClients[id] = client;

      final Uri uri = Uri.parse(task.url);
      final HttpClientRequest request = await client.getUrl(uri);
      request.followRedirects = true;

      task.headers.forEach((String k, String v) => request.headers.set(k, v));

      final bool requestingRange = existingBytes > 0;
      if (requestingRange) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
        final String? validator = task.eTag ?? task.lastModified;
        if (validator != null && validator.isNotEmpty) {
          request.headers.set(HttpHeaders.ifRangeHeader, validator);
        }
      }

      final HttpClientResponse response = await request.close();
      if (_disposed || _tasks[id]?.status != DownloadStatus.downloading) {
        await _stopTaskConnection(id);
        return;
      }

      if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable &&
          requestingRange &&
          allowRangeResetRetry) {
        await response.drain<void>();
        await _stopTaskConnection(id);
        _deletePartFile(task.savePath);
        final DownloadTask resetTask = _tasks[id]!.copyWith(
          downloadedBytes: 0,
          resumable: false,
        );
        _tasks[id] = resetTask;
        await _startDownload(resetTask, allowRangeResetRetry: false);
        return;
      }

      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.partialContent) {
        await response.drain<void>();
        throw HttpException('Server returned HTTP ${response.statusCode}', uri: uri);
      }

      final bool gotPartial = response.statusCode == HttpStatus.partialContent && requestingRange;
      final String? acceptRanges = response.headers.value(HttpHeaders.acceptRangesHeader);
      final String? contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
      final bool serverSupportsRange = gotPartial ||
          (acceptRanges != null && acceptRanges.toLowerCase().contains('bytes'));

      int total = task.totalBytes;
      if (gotPartial && contentRange != null) {
        final int? parsedTotal = _parseTotalFromContentRange(contentRange);
        if (parsedTotal != null && parsedTotal > 0) {
          total = parsedTotal;
        } else if (response.contentLength > 0) {
          total = existingBytes + response.contentLength;
        }
      } else if (response.contentLength > 0) {
        total = response.contentLength;
      } else if (!gotPartial) {
        total = 0;
      }

      // If the server ignored Range and returned 200 OK, truncate partial file and start from 0.
      final FileMode fileMode = gotPartial ? FileMode.append : FileMode.write;
      if (!gotPartial) {
        existingBytes = 0;
      }

      final String? eTag = response.headers.value(HttpHeaders.etagHeader);
      final String? lastModified = response.headers.value(HttpHeaders.lastModifiedHeader);

      _tasks[id] = _tasks[id]!.copyWith(
        totalBytes: total,
        downloadedBytes: existingBytes,
        resumable: serverSupportsRange,
        eTag: eTag ?? task.eTag,
        lastModified: lastModified ?? task.lastModified,
      );
      _lastSecondBytes[id] = existingBytes;
      _safeNotify();

      final IOSink sink = partFile.openWrite(mode: fileMode);
      _activeSinks[id] = sink;

      int currentDownloaded = existingBytes;

      final StreamSubscription<List<int>> subscription = response.listen(
        (List<int> chunk) {
          if (_disposed) return;
          sink.add(chunk);
          currentDownloaded += chunk.length;
          final DownloadTask? current = _tasks[id];
          if (current != null) {
            _tasks[id] = current.copyWith(downloadedBytes: currentDownloaded);
          }
          final DateTime now = DateTime.now();
          final DateTime? lastPersist = _lastPersistAt[id];
          if (lastPersist == null || now.difference(lastPersist).inSeconds >= 4) {
            _lastPersistAt[id] = now;
            _persist();
          }
        },
        onError: (Object error) async {
          await _handleDownloadFailure(id, error, transient: _isTransientError(error));
        },
        onDone: () async {
          await _stopTaskConnection(id);
          final DownloadTask? latest = _tasks[id];
          if (latest == null || latest.status != DownloadStatus.downloading) {
            return;
          }
          await _finalizeDownload(latest, partFile, currentDownloaded);
        },
        cancelOnError: true,
      );

      _activeSubscriptions[id] = subscription;
    } catch (e) {
      await _handleDownloadFailure(id, e, transient: _isTransientError(e));
    }
  }

  Future<void> _finalizeDownload(
    DownloadTask task,
    File partFile,
    int currentDownloaded,
  ) async {
    final String id = task.id;
    try {
      if (!partFile.existsSync()) {
        throw const FileSystemException('Partial download file is missing.');
      }
      final int actualBytes = partFile.lengthSync();
      if (actualBytes == 0) {
        throw const HttpException('Downloaded file is empty (0 bytes).');
      }
      if (task.totalBytes > 0 && actualBytes != task.totalBytes) {
        throw HttpException(
          'Integrity check failed: expected ${task.totalBytes} bytes, got $actualBytes bytes.',
        );
      }

      final File finalFile = File(task.savePath);
      if (finalFile.existsSync()) {
        finalFile.deleteSync();
      }
      partFile.renameSync(task.savePath);

      final List<DownloadedSubtitle> downloadedSubs =
          await _downloadSubtitles(task);

      _tasks[id] = task.copyWith(
        status: DownloadStatus.completed,
        downloadedBytes: actualBytes,
        totalBytes: actualBytes,
        completedAt: DateTime.now(),
        speedBytesPerSec: 0,
        integrityVerified: true,
        subtitles: downloadedSubs,
        clearError: true,
      );
    } catch (e) {
      AppLog.error('Download integrity/finalization error for ${task.title}', e, null, 'DownloadManager');
      _tasks[id] = task.copyWith(
        status: DownloadStatus.failed,
        error: 'Failed to finalize file: $e',
        speedBytesPerSec: 0,
        integrityVerified: false,
      );
    }

    await _persist();
    _safeNotify();
    _processQueue();
  }

  Future<List<DownloadedSubtitle>> _downloadSubtitles(DownloadTask task) async {
    if (task.subtitles.isEmpty) return task.subtitles;
    final List<DownloadedSubtitle> updated = <DownloadedSubtitle>[];
    for (int i = 0; i < task.subtitles.length; i++) {
      final DownloadedSubtitle sub = task.subtitles[i];
      if (sub.localPath != null && File(sub.localPath!).existsSync()) {
        updated.add(sub);
        continue;
      }
      try {
        final Uri uri = Uri.parse(sub.url);
        final String ext = uri.path.toLowerCase().endsWith('.srt')
            ? '.srt'
            : (uri.path.toLowerCase().endsWith('.ass') ? '.ass' : '.vtt');
        final String langTag = (sub.language ?? 'sub$i').replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
        final String subPath = '${task.savePath}.$langTag.$i$ext';
        final HttpClient client = _httpClientFactory();
        try {
          final HttpClientRequest req = await client.getUrl(uri);
          task.headers.forEach((String k, String v) => req.headers.set(k, v));
          final HttpClientResponse res = await req.close();
          if (res.statusCode == 200) {
            final IOSink subSink = File(subPath).openWrite();
            await res.pipe(subSink);
            updated.add(sub.copyWith(localPath: subPath));
          } else {
            await res.drain<void>();
            updated.add(sub);
          }
        } finally {
          client.close(force: true);
        }
      } catch (e) {
        AppLog.warning('Subtitle download skipped (${sub.label}): $e', 'DownloadManager');
        updated.add(sub);
      }
    }
    return updated;
  }

  Future<void> _handleDownloadFailure(
    String id,
    Object error, {
    required bool transient,
  }) async {
    AppLog.error('Download error for $id', error, null, 'DownloadManager');
    await _stopTaskConnection(id);
    final DownloadTask? current = _tasks[id];
    if (current == null || current.status == DownloadStatus.paused || current.status == DownloadStatus.cancelled) {
      return;
    }

    if (autoRetry && transient && current.retryCount < current.maxRetries) {
      final int nextAttempt = current.retryCount + 1;
      _tasks[id] = current.copyWith(
        status: DownloadStatus.pending,
        retryCount: nextAttempt,
        speedBytesPerSec: 0,
        error: 'Retrying ($nextAttempt/${current.maxRetries})...',
      );
      await _persist();
      _safeNotify();

      final Duration delay = _retryDelayBuilder(nextAttempt);
      _retryTimers[id]?.cancel();
      _retryTimers[id] = Timer(delay, () {
        _retryTimers.remove(id);
        if (!_disposed && _tasks[id]?.status == DownloadStatus.pending) {
          _processQueue();
        }
      });
      return;
    }

    _tasks[id] = current.copyWith(
      status: DownloadStatus.failed,
      error: error.toString(),
      speedBytesPerSec: 0,
    );
    await _persist();
    _safeNotify();
    _processQueue();
  }

  bool _isTransientError(Object error) {
    if (error is SocketException || error is TimeoutException || error is HandshakeException) {
      return true;
    }
    if (error is HttpException) {
      final String msg = error.message.toLowerCase();
      return msg.contains('connection closed') ||
          msg.contains('http 502') ||
          msg.contains('http 503') ||
          msg.contains('http 504') ||
          msg.contains('http 429');
    }
    return false;
  }

  int? _parseTotalFromContentRange(String header) {
    // Format: bytes 100-199/500 or bytes 100-199/*
    final int slash = header.lastIndexOf('/');
    if (slash < 0 || slash == header.length - 1) return null;
    final String tail = header.substring(slash + 1).trim();
    if (tail == '*') return null;
    return int.tryParse(tail);
  }

  Future<void> _persist() async {
    if (_disposed) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> raw =
          _tasks.values.map((DownloadTask t) => t.toJson()).toList();
      await prefs.setString(_prefKey, jsonEncode(raw));
    } catch (_) {}
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _speedTicker?.cancel();
    for (final Timer t in _retryTimers.values) {
      t.cancel();
    }
    _retryTimers.clear();
    for (final StreamSubscription<List<int>> sub in _activeSubscriptions.values) {
      sub.cancel();
    }
    _activeSubscriptions.clear();
    for (final IOSink sink in _activeSinks.values) {
      sink.close();
    }
    _activeSinks.clear();
    for (final HttpClient client in _activeClients.values) {
      client.close(force: true);
    }
    _activeClients.clear();
    super.dispose();
  }
}
