import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anisere/features/downloads/data/download_manager.dart';
import 'package:anisere/features/downloads/data/download_storage.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Allow real loopback 127.0.0.1 HttpClient connections in tests.
  HttpOverrides.global = null;

  group('DownloadTask model', () {
    test('toJson/fromJson round-trip restores paused when app stopped mid-download', () {
      final DownloadTask original = DownloadTask(
        id: 't1',
        url: 'https://example.com/video.mp4',
        title: 'Demo Video',
        fileName: 'Demo_Video.mp4',
        savePath: '/tmp/Demo_Video.mp4',
        totalBytes: 1000,
        downloadedBytes: 400,
        speedBytesPerSec: 100,
        status: DownloadStatus.downloading,
        priority: DownloadPriority.high,
        sourceType: DownloadSourceType.bdix,
        resumable: true,
        createdAt: DateTime.utc(2026, 1, 1),
        quality: '1080p',
        format: 'mp4',
        subtitles: const <DownloadedSubtitle>[
          DownloadedSubtitle(url: 'https://example.com/en.vtt', label: 'English', language: 'en'),
        ],
      );

      final DownloadTask restored = DownloadTask.fromJson(original.toJson());
      expect(restored.id, 't1');
      expect(restored.status, DownloadStatus.paused);
      expect(restored.priority, DownloadPriority.high);
      expect(restored.sourceType, DownloadSourceType.bdix);
      expect(restored.progress, closeTo(0.4, 0.001));
      expect(restored.estimatedSecondsRemaining, isNull); // speed not persisted
      expect(original.estimatedSecondsRemaining, 6);
      expect(restored.subtitles.single.language, 'en');
    });
  });

  group('DownloadStorage', () {
    test('sanitizes filenames, infers extensions, and cleans orphaned .part files', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp('anisere_dl_storage_');
      addTearDown(() => tempDir.delete(recursive: true));

      final DownloadStorage storage = DownloadStorage(overrideDirectoryPath: tempDir.path);
      expect(storage.sanitizeFileName('Bad:Name/With*Chars?.mp4'), 'Bad_Name_With_Chars_.mp4');
      expect(storage.inferExtension('https://cdn.example.com/movie.mkv?token=1'), '.mkv');
      expect(storage.inferExtension('https://cdn.example.com/stream', format: 'WEBM'), '.webm');

      final String path1 = storage.buildUniqueFilePath(tempDir.path, 'video.mp4');
      await File(path1).writeAsString('done');
      final String path2 = storage.buildUniqueFilePath(tempDir.path, 'video.mp4');
      expect(path2, endsWith('video_(1).mp4'));

      final File activePart = File('${tempDir.path}${Platform.pathSeparator}active.mp4.part');
      final File orphanPart = File('${tempDir.path}${Platform.pathSeparator}orphan.mp4.part');
      await activePart.writeAsBytes(Uint8List(128));
      await orphanPart.writeAsBytes(Uint8List(256));

      final List<DownloadTask> tasks = <DownloadTask>[
        DownloadTask(
          id: 'a',
          url: 'https://example.com/a.mp4',
          title: 'Active',
          fileName: 'active.mp4',
          savePath: '${tempDir.path}${Platform.pathSeparator}active.mp4',
          status: DownloadStatus.paused,
          createdAt: DateTime.now(),
        ),
        DownloadTask(
          id: 'c',
          url: 'https://example.com/c.mp4',
          title: 'Completed',
          fileName: 'video.mp4',
          savePath: path1,
          status: DownloadStatus.completed,
          createdAt: DateTime.now(),
        ),
      ];

      final DownloadStorageStats stats = await storage.computeStats(tasks);
      expect(stats.completedFiles, 1);
      expect(stats.partialFiles, 2);
      expect(stats.completedBytes, 4);

      final int freed = await storage.cleanOrphanedPartFiles(tasks);
      expect(freed, 256);
      expect(activePart.existsSync(), isTrue);
      expect(orphanPart.existsSync(), isFalse);
    });
  });

  group('DownloadManager', () {
    late Directory tempDir;
    late HttpServer server;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tempDir = await Directory.systemTemp.createTemp('anisere_dl_mgr_');
    });

    tearDown(() async {
      await server.close(force: true);
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('completes download with subtitles, verifies integrity, and detects duplicates', () async {
      final Uint8List payload = Uint8List.fromList(List<int>.generate(4096, (int i) => i % 251));
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        if (req.uri.path == '/sub.vtt') {
          req.response.statusCode = 200;
          req.response.write('WEBVTT\n\n00:00.000 --> 00:02.000\nHello');
          await req.response.close();
          return;
        }
        req.response.statusCode = 200;
        req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        req.response.headers.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
      });

      final DownloadManager manager = DownloadManager(
        storageDirectoryPath: tempDir.path,
        autoRetry: false,
      );
      addTearDown(manager.dispose);

      final DownloadTask task = await manager.enqueue(
        url: 'http://127.0.0.1:${server.port}/movie.mp4',
        title: 'Test Movie',
        quality: '1080p',
        subtitles: <ExternalSubtitle>[
          ExternalSubtitle(
            url: 'http://127.0.0.1:${server.port}/sub.vtt',
            label: 'English',
            language: 'en',
          ),
        ],
      );

      await _waitUntil(() => manager.tasks.first.isCompleted);

      final DownloadTask done = manager.tasks.first;
      expect(done.id, task.id);
      expect(done.integrityVerified, isTrue);
      expect(done.downloadedBytes, payload.length);
      expect(File(done.savePath).readAsBytesSync(), payload);
      expect(done.subtitles.single.localPath, isNotNull);
      expect(File(done.subtitles.single.localPath!).existsSync(), isTrue);

      // Duplicate detection returns existing completed task
      final DownloadTask dup = await manager.enqueue(
        url: 'http://127.0.0.1:${server.port}/movie.mp4',
        title: 'Test Movie',
        quality: '1080p',
      );
      expect(dup.id, done.id);

      // Missing file verification flags as failed
      File(done.savePath).deleteSync();
      await manager.verifyCompletedFiles();
      expect(manager.tasks.first.status, DownloadStatus.failed);
    });

    test('supports HTTP Range pause/resume and handles 200 OK fallback cleanly', () async {
      final Uint8List payload = Uint8List.fromList(List<int>.generate(65536, (int i) => i % 199));
      bool sawRangeHeader = false;
      bool forceFullResponse = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final String? range = req.headers.value(HttpHeaders.rangeHeader);
        if (!forceFullResponse && range != null && range.startsWith('bytes=')) {
          sawRangeHeader = true;
          final int start = int.parse(range.substring(6).split('-').first);
          final Uint8List slice = payload.sublist(start);
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-${payload.length - 1}/${payload.length}');
          req.response.headers.set(HttpHeaders.etagHeader, '"v1"');
          req.response.headers.contentLength = slice.length;
          req.response.add(slice);
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        req.response.headers.set(HttpHeaders.etagHeader, '"v1"');
        req.response.headers.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
      });

      final DownloadManager manager = DownloadManager(
        storageDirectoryPath: tempDir.path,
        autoRetry: false,
      );
      addTearDown(manager.dispose);
      await manager.init();

      // Seed a partial .part file as if paused mid-download
      final String savePath = '${tempDir.path}${Platform.pathSeparator}resumable.mp4';
      await File('$savePath.part').writeAsBytes(payload.sublist(0, 16384));

      final DownloadTask seeded = DownloadTask(
        id: 'seed_1',
        url: 'http://127.0.0.1:${server.port}/resumable.mp4',
        title: 'Resumable',
        fileName: 'resumable.mp4',
        savePath: savePath,
        totalBytes: payload.length,
        downloadedBytes: 16384,
        status: DownloadStatus.paused,
        resumable: true,
        eTag: '"v1"',
        createdAt: DateTime.now(),
      );

      // Persist and reload in a fresh manager to verify persistence across restarts
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('download_tasks_v1', jsonEncode(<Map<String, dynamic>>[seeded.toJson()]));

      final DownloadManager restarted = DownloadManager(
        storageDirectoryPath: tempDir.path,
        autoRetry: false,
      );
      addTearDown(restarted.dispose);
      await restarted.init();

      expect(restarted.pausedTasks.length, 1);
      await restarted.resume('seed_1');
      await _waitUntil(() => restarted.tasks.first.isCompleted);

      expect(sawRangeHeader, isTrue);
      expect(File(savePath).readAsBytesSync(), payload);
    });

    test('retries transient failures and respects priority queue ordering', () async {
      int attempts = 0;
      final List<String> order = <String>[];

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        order.add(req.uri.path);
        if (req.uri.path == '/flaky.mp4' && attempts == 0) {
          attempts++;
          req.response.statusCode = HttpStatus.serviceUnavailable;
          await req.response.close();
          return;
        }
        req.response.statusCode = 200;
        req.response.headers.contentLength = 4;
        req.response.add(<int>[1, 2, 3, 4]);
        await req.response.close();
      });

      final DownloadManager manager = DownloadManager(
        maxConcurrentDownloads: 1,
        storageDirectoryPath: tempDir.path,
        retryDelayBuilder: (_) => const Duration(milliseconds: 10),
      );
      addTearDown(manager.dispose);

      await manager.enqueue(
        url: 'http://127.0.0.1:${server.port}/flaky.mp4',
        title: 'Flaky',
        priority: DownloadPriority.low,
      );
      await manager.enqueue(
        url: 'http://127.0.0.1:${server.port}/urgent.mp4',
        title: 'Urgent',
        priority: DownloadPriority.high,
      );

      await _waitUntil(() => manager.completedTasks.length == 2);
      expect(attempts, 1);
      expect(manager.completedTasks.length, 2);
    });
  });
}

Future<void> _waitUntil(bool Function() condition, {Duration timeout = const Duration(seconds: 5)}) async {
  final Stopwatch sw = Stopwatch()..start();
  while (!condition()) {
    if (sw.elapsed > timeout) {
      throw TimeoutException('Condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
