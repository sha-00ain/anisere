import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A short, stable file name for [url] (16 hex characters).
String imageCacheKey(String url) {
  int first = 0x811c9dc5;
  int second = 0x9747b28c;
  for (final int unit in utf8.encode(url)) {
    first = ((first ^ unit) * 0x01000193) & 0xFFFFFFFF;
    second = ((second ^ unit) * 0x01000193) & 0xFFFFFFFF;
    second = ((second << 5) | (second >> 27)) & 0xFFFFFFFF;
  }
  return first.toRadixString(16).padLeft(8, '0') + second.toRadixString(16).padLeft(8, '0');
}

/// Keeps downloaded poster and backdrop images on disk, so they show instantly the next time
/// and cost no data. Pure Dart (no database plugin), so it also works on Windows.
///
/// Files older than [maxAge] are downloaded again. When the folder grows past [maxBytes] the
/// oldest files are deleted.
class ImageDiskCache {
  ImageDiskCache({
    required this.client,
    required this.directory,
    this.maxBytes = 150 * 1024 * 1024,
    this.maxAge = const Duration(days: 14),
    this.maxFileBytes = 6 * 1024 * 1024,
  });

  final http.Client client;
  final Directory directory;
  final int maxBytes;
  final Duration maxAge;
  final int maxFileBytes;

  final Map<String, Future<File?>> _inflight = <String, Future<File?>>{};
  int _writesSinceTrim = 0;

  File _fileFor(String url) =>
      File('${directory.path}${Platform.pathSeparator}${imageCacheKey(url)}');

  /// The cached file for [url], downloading it first when needed. Null when it cannot be had.
  /// Many callers asking for the same address share one download.
  Future<File?> fetch(String url) {
    return _inflight[url] ??= _fetch(url).whenComplete(() {
      _inflight.remove(url);
    });
  }

  Future<File?> _fetch(String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
      return null;
    }
    try {
      final File file = _fileFor(url);
      if (await file.exists()) {
        final DateTime modified = await file.lastModified();
        if (DateTime.now().difference(modified) < maxAge) {
          return file;
        }
      }
      final http.Response response = await client.get(uri).timeout(const Duration(seconds: 15));
      final Uint8List bytes = response.bodyBytes;
      final String? type = response.headers['content-type'];
      final bool notAnImage = type != null && !type.toLowerCase().startsWith('image/');
      if (response.statusCode != 200 || bytes.isEmpty || bytes.length > maxFileBytes || notAnImage) {
        return null;
      }
      await directory.create(recursive: true);
      final File part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await part.rename(file.path);
      _writesSinceTrim++;
      if (_writesSinceTrim >= 20) {
        _writesSinceTrim = 0;
        unawaited(trim());
      }
      return file;
    } catch (_) {
      return null;
    }
  }

  /// Total size of the cached files in bytes.
  Future<int> sizeOnDisk() async {
    int total = 0;
    try {
      if (!await directory.exists()) {
        return 0;
      }
      await for (final FileSystemEntity entity in directory.list()) {
        if (entity is File) {
          total += await entity.length();
        }
      }
    } catch (_) {
      // Unreadable folder: report what was counted.
    }
    return total;
  }

  /// Deletes the oldest files until the folder is at most 80% of [maxBytes].
  Future<void> trim() async {
    try {
      if (!await directory.exists()) {
        return;
      }
      final List<({File file, int size, DateTime time})> entries =
          <({File file, int size, DateTime time})>[];
      int total = 0;
      await for (final FileSystemEntity entity in directory.list()) {
        if (entity is File) {
          final FileStat stat = await entity.stat();
          entries.add((file: entity, size: stat.size, time: stat.modified));
          total += stat.size;
        }
      }
      if (total <= maxBytes) {
        return;
      }
      entries.sort(
        (({File file, int size, DateTime time}) a, ({File file, int size, DateTime time}) b) =>
            a.time.compareTo(b.time),
      );
      for (final ({File file, int size, DateTime time}) entry in entries) {
        if (total <= maxBytes * 0.8) {
          break;
        }
        await entry.file.delete();
        total -= entry.size;
      }
    } catch (_) {
      // Trimming is only housekeeping.
    }
  }

  /// Deletes every cached file. Returns how many bytes were freed.
  Future<int> clear() async {
    final int before = await sizeOnDisk();
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Some files may be in use; the rest is gone.
    }
    return before - await sizeOnDisk();
  }
}
