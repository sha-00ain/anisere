import 'dart:io';

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:anisere/features/downloads/domain/download_task.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DownloadStorageStats {
  const DownloadStorageStats({
    required this.directoryPath,
    required this.completedBytes,
    required this.partialBytes,
    required this.subtitleBytes,
    required this.completedFiles,
    required this.partialFiles,
  });

  final String directoryPath;
  final int completedBytes;
  final int partialBytes;
  final int subtitleBytes;
  final int completedFiles;
  final int partialFiles;

  int get totalBytes => completedBytes + partialBytes + subtitleBytes;
}

/// Manages download directory configuration, file naming, disk usage metrics,
/// and orphaned partial/cache cleanup.
class DownloadStorage {
  DownloadStorage({String? overrideDirectoryPath})
      : _overrideDirectoryPath = overrideDirectoryPath;

  static const String customPathPrefKey = 'download_custom_directory_v1';
  final String? _overrideDirectoryPath;

  Future<String> resolveDirectoryPath() async {
    if (_overrideDirectoryPath != null && _overrideDirectoryPath.isNotEmpty) {
      await _ensureExists(_overrideDirectoryPath);
      return _overrideDirectoryPath;
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? custom = prefs.getString(customPathPrefKey);
      if (custom != null && custom.trim().isNotEmpty) {
        final Directory customDir = Directory(custom.trim());
        if (await _ensureWritable(customDir)) {
          return customDir.path;
        }
      }
    } catch (_) {}

    return resolveDefaultDirectoryPath();
  }

  Future<String> resolveDefaultDirectoryPath() async {
    try {
      if (Platform.isWindows) {
        final String? localAppData = Platform.environment['LOCALAPPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          final String target = '$localAppData\\AniSere\\Downloads';
          await _ensureExists(target);
          return target;
        }
      }
      final Directory docs = await getApplicationDocumentsDirectory();
      final String target = '${docs.path}${Platform.pathSeparator}AniSere${Platform.pathSeparator}Downloads';
      await _ensureExists(target);
      return target;
    } catch (e) {
      AppLog.warning('Falling back to temp downloads directory: $e', 'DownloadStorage');
      final String fallback = '${Directory.systemTemp.path}${Platform.pathSeparator}anisere_downloads';
      await _ensureExists(fallback);
      return fallback;
    }
  }

  Future<String?> getCustomDirectoryPath() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? path = prefs.getString(customPathPrefKey);
    if (path == null || path.trim().isEmpty) return null;
    return path.trim();
  }

  Future<bool> setCustomDirectoryPath(String? path) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (path == null || path.trim().isEmpty) {
      await prefs.remove(customPathPrefKey);
      return true;
    }
    final Directory dir = Directory(path.trim());
    if (!await _ensureWritable(dir)) {
      return false;
    }
    await prefs.setString(customPathPrefKey, dir.path);
    return true;
  }

  Future<void> _ensureExists(String path) async {
    final Directory dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  Future<bool> _ensureWritable(Directory dir) async {
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final File probe = File('${dir.path}${Platform.pathSeparator}.anisere_write_test');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  String buildUniqueFilePath(String directoryPath, String desiredFileName) {
    final String sanitized = sanitizeFileName(desiredFileName);
    final int dot = sanitized.lastIndexOf('.');
    final String stem = dot > 0 ? sanitized.substring(0, dot) : sanitized;
    final String ext = dot > 0 ? sanitized.substring(dot) : '';

    String candidate = '$directoryPath${Platform.pathSeparator}$sanitized';
    int suffix = 1;
    while (File(candidate).existsSync() || File('$candidate.part').existsSync()) {
      candidate = '$directoryPath${Platform.pathSeparator}${stem}_($suffix)$ext';
      suffix++;
    }
    return candidate;
  }

  String sanitizeFileName(String name) {
    final String cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'media_${DateTime.now().millisecondsSinceEpoch}.mp4';
    }
    return cleaned.length > 140 ? cleaned.substring(0, 140) : cleaned;
  }

  String inferExtension(String url, {String? format, String? contentType}) {
    final String? fromFormat = _extFromLabel(format);
    if (fromFormat != null) return fromFormat;

    final Uri? uri = Uri.tryParse(url);
    final String path = uri?.path.toLowerCase() ?? '';
    for (final String ext in const <String>['.mp4', '.mkv', '.webm', '.avi', '.mov', '.m4v', '.ts']) {
      if (path.endsWith(ext)) return ext;
    }

    final String ct = (contentType ?? '').toLowerCase();
    if (ct.contains('webm')) return '.webm';
    if (ct.contains('matroska') || ct.contains('mkv')) return '.mkv';
    if (ct.contains('mp2t')) return '.ts';
    return '.mp4';
  }

  String? _extFromLabel(String? format) {
    if (format == null) return null;
    final String f = format.toLowerCase().trim();
    if (f.contains('mkv')) return '.mkv';
    if (f.contains('webm')) return '.webm';
    if (f.contains('mp4')) return '.mp4';
    if (f.contains('avi')) return '.avi';
    if (f.contains('mov')) return '.mov';
    return null;
  }

  Future<DownloadStorageStats> computeStats(List<DownloadTask> tasks) async {
    final String dirPath = await resolveDirectoryPath();
    final Directory dir = Directory(dirPath);

    int completedBytes = 0;
    int partialBytes = 0;
    int subtitleBytes = 0;
    int completedFiles = 0;
    int partialFiles = 0;

    final Set<String> countedPaths = <String>{};

    for (final DownloadTask task in tasks) {
      if (task.isCompleted && task.savePath.isNotEmpty) {
        final File f = File(task.savePath);
        if (await f.exists()) {
          completedBytes += await f.length();
          completedFiles++;
          countedPaths.add(f.path);
        }
      }
      for (final DownloadedSubtitle sub in task.subtitles) {
        final String? lp = sub.localPath;
        if (lp != null && lp.isNotEmpty) {
          final File sf = File(lp);
          if (await sf.exists()) {
            subtitleBytes += await sf.length();
            countedPaths.add(sf.path);
          }
        }
      }
    }

    if (await dir.exists()) {
      await for (final FileSystemEntity entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        if (countedPaths.contains(entity.path)) continue;
        if (entity.path.endsWith('.part')) {
          partialBytes += await entity.length();
          partialFiles++;
        }
      }
    }

    return DownloadStorageStats(
      directoryPath: dirPath,
      completedBytes: completedBytes,
      partialBytes: partialBytes,
      subtitleBytes: subtitleBytes,
      completedFiles: completedFiles,
      partialFiles: partialFiles,
    );
  }

  /// Deletes `.part` files in [directoryPath] that do not belong to any active/paused task.
  Future<int> cleanOrphanedPartFiles(List<DownloadTask> tasks) async {
    final String dirPath = await resolveDirectoryPath();
    final Directory dir = Directory(dirPath);
    if (!await dir.exists()) return 0;

    final Set<String> activePartPaths = <String>{
      for (final DownloadTask t in tasks)
        if ((t.isActive || t.isPaused || t.isFailed) && t.savePath.isNotEmpty) '${t.savePath}.part',
    };

    int freed = 0;
    await for (final FileSystemEntity entity in dir.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.part')) {
        if (!activePartPaths.contains(entity.path)) {
          try {
            freed += await entity.length();
            await entity.delete();
          } catch (_) {}
        }
      }
    }
    return freed;
  }
}
