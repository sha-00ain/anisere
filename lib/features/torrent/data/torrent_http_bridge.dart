import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:anisere/core/diagnostics/app_log.dart';
import 'package:mime/mime.dart';

/// Abstraction over a torrent-backed (or file-backed) random-access byte stream
/// used by [TorrentHttpBridge] to serve HTTP Range requests to MediaKit.
abstract class TorrentByteSource {
  String get fileName;
  int get totalLength;

  /// Called when an HTTP request seeks to [byteOffset] so the torrent engine
  /// can prioritize the corresponding pieces immediately.
  void onSeek(int byteOffset);

  /// Reads up to [length] bytes starting at [offset]. Returns `null` if the
  /// source was closed/stopped or timed out waiting for pieces.
  Future<List<int>?> readRange(
    int offset,
    int length, {
    required bool Function() isCancelled,
  });
}

/// Safe, loopback-only (`127.0.0.1`) HTTP Range streaming bridge for MediaKit.
///
/// Security:
/// - Binds strictly to [InternetAddress.loopbackIPv4] (never `0.0.0.0`).
/// - Requires an unguessable per-session token in every request path.
/// - Supports `GET`, `HEAD`, `Range: bytes=...` (`206 Partial Content`), and `416` handling.
class TorrentHttpBridge {
  TorrentHttpBridge({
    Duration readTimeout = const Duration(seconds: 30),
  }) : _readTimeout = readTimeout {
    final Random rng = Random.secure();
    final List<int> bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    _token = bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  final Duration _readTimeout;
  late final String _token;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  final Map<int, TorrentByteSource> _sources = <int, TorrentByteSource>{};
  bool _closed = false;

  int? get port => _server?.port;
  bool get isRunning => _server != null && !_closed;

  Future<void> ensureStarted() async {
    if (_closed) {
      throw StateError('TorrentHttpBridge has been disposed.');
    }
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _subscription = _server!.listen(
      _handleRequest,
      onError: (Object error) {
        AppLog.warning('Torrent HTTP bridge error: $error', 'TorrentHttpBridge');
      },
    );
  }

  String registerStream(int streamId, TorrentByteSource source) {
    final HttpServer? server = _server;
    if (server == null || _closed) {
      throw StateError('TorrentHttpBridge is not started.');
    }
    _sources[streamId] = source;
    final String safeName = Uri.encodeComponent(
      source.fileName.split('/').last.split('\\').last,
    );
    return 'http://127.0.0.1:${server.port}/stream/$_token/$streamId/$safeName';
  }

  void unregisterStream(int streamId) {
    _sources.remove(streamId);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        request.response.headers.set(HttpHeaders.allowHeader, 'GET, HEAD');
        await request.response.close();
        return;
      }

      // Expected path: /stream/<token>/<streamId>/<fileName>
      final List<String> segments = request.uri.pathSegments;
      if (segments.length < 3 || segments[0] != 'stream' || segments[1] != _token) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      final int? streamId = int.tryParse(segments[2]);
      final TorrentByteSource? source = streamId == null ? null : _sources[streamId];
      if (source == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final int totalLength = source.totalLength;
      if (totalLength <= 0) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
        return;
      }

      final String? rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      int start = 0;
      int end = totalLength - 1;
      bool isPartial = false;

      if (rangeHeader != null && rangeHeader.trim().isNotEmpty) {
        final _ByteRange? parsed = _parseRangeHeader(rangeHeader, totalLength);
        if (parsed == null) {
          request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          request.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$totalLength');
          await request.response.close();
          return;
        }
        start = parsed.start;
        end = parsed.end;
        isPartial = true;
      }

      final int contentLength = end - start + 1;
      final String? detectedMime = lookupMimeType(source.fileName);
      final ContentType contentType = detectedMime != null
          ? ContentType.parse(detectedMime)
          : ContentType('application', 'octet-stream');

      request.response.statusCode =
          isPartial ? HttpStatus.partialContent : HttpStatus.ok;
      request.response.headers.contentType = contentType;
      request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      request.response.headers.contentLength = contentLength;
      if (isPartial) {
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$totalLength',
        );
      }

      if (request.method == 'HEAD') {
        await request.response.close();
        return;
      }

      source.onSeek(start);

      bool clientDisconnected = false;
      request.response.done.catchError((_) {
        clientDisconnected = true;
      });

      const int chunkSize = 64 * 1024;
      int cursor = start;
      final Stopwatch waitWatch = Stopwatch()..start();

      while (cursor <= end &&
          !_closed &&
          !clientDisconnected &&
          _sources.containsKey(streamId)) {
        final int remaining = end - cursor + 1;
        final int toRead = remaining < chunkSize ? remaining : chunkSize;

        final List<int>? data = await source.readRange(
          cursor,
          toRead,
          isCancelled: () =>
              _closed ||
              clientDisconnected ||
              !_sources.containsKey(streamId) ||
              waitWatch.elapsed > _readTimeout,
        );

        if (data == null || data.isEmpty) {
          break;
        }

        waitWatch.reset();
        try {
          request.response.add(data);
          cursor += data.length;
        } catch (_) {
          clientDisconnected = true;
          break;
        }
      }

      try {
        await request.response.close();
      } catch (_) {}
    } catch (e) {
      AppLog.warning('Torrent HTTP request error: $e', 'TorrentHttpBridge');
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  _ByteRange? _parseRangeHeader(String header, int totalLength) {
    final String normalized = header.trim().toLowerCase();
    if (!normalized.startsWith('bytes=')) return null;
    final String spec = normalized.substring(6).split(',').first.trim();
    final int dash = spec.indexOf('-');
    if (dash < 0) return null;

    final String left = spec.substring(0, dash).trim();
    final String right = spec.substring(dash + 1).trim();

    int start;
    int end;
    if (left.isEmpty) {
      // Suffix range: bytes=-500
      final int? suffix = int.tryParse(right);
      if (suffix == null || suffix <= 0) return null;
      start = (totalLength - suffix).clamp(0, totalLength - 1);
      end = totalLength - 1;
    } else {
      final int? parsedStart = int.tryParse(left);
      if (parsedStart == null || parsedStart < 0 || parsedStart >= totalLength) {
        return null;
      }
      start = parsedStart;
      if (right.isEmpty) {
        end = totalLength - 1;
      } else {
        final int? parsedEnd = int.tryParse(right);
        if (parsedEnd == null || parsedEnd < start) return null;
        end = parsedEnd >= totalLength ? totalLength - 1 : parsedEnd;
      }
    }
    return _ByteRange(start, end);
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _sources.clear();
    await _subscription?.cancel();
    await _server?.close(force: true);
    _server = null;
  }
}

class _ByteRange {
  const _ByteRange(this.start, this.end);
  final int start;
  final int end;
}
