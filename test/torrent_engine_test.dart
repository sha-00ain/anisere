import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anisere/features/torrent/data/dart_torrent_engine.dart';
import 'package:anisere/features/torrent/data/torrent_http_bridge.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:b_encode_decode/b_encode_decode.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class _FakeByteSource implements TorrentByteSource {
  _FakeByteSource(this.fileName, this.bytes);

  @override
  final String fileName;
  final Uint8List bytes;
  final List<int> seeks = <int>[];

  @override
  int get totalLength => bytes.length;

  @override
  void onSeek(int byteOffset) => seeks.add(byteOffset);

  @override
  Future<List<int>?> readRange(
    int offset,
    int length, {
    required bool Function() isCancelled,
  }) async {
    if (offset >= bytes.length) return const <int>[];
    final int end = (offset + length).clamp(0, bytes.length);
    return bytes.sublist(offset, end);
  }
}

void main() {
  group('TorrentHttpBridge', () {
    late TorrentHttpBridge bridge;

    setUp(() async {
      bridge = TorrentHttpBridge();
      await bridge.ensureStarted();
    });

    tearDown(() async {
      await bridge.dispose();
    });

    test('serves GET, HEAD, and 206 Range requests and rejects invalid tokens', () async {
      final Uint8List payload = Uint8List.fromList(List<int>.generate(256, (int i) => i));
      final _FakeByteSource source = _FakeByteSource('episode.mp4', payload);
      final String url = bridge.registerStream(1, source);
      final Uri uri = Uri.parse(url);
      expect(uri.host, '127.0.0.1');

      final http.Response headRes = await http.head(uri);
      expect(headRes.statusCode, 200);
      expect(headRes.headers['accept-ranges'], 'bytes');
      expect(headRes.headers['content-length'], '256');

      final http.Response rangeRes = await http.get(
        uri,
        headers: const <String, String>{'Range': 'bytes=10-29'},
      );
      expect(rangeRes.statusCode, 206);
      expect(rangeRes.headers['content-range'], 'bytes 10-29/256');
      expect(rangeRes.bodyBytes, payload.sublist(10, 30));
      expect(source.seeks, contains(10));

      final http.Response badRange = await http.get(
        uri,
        headers: const <String, String>{'Range': 'bytes=999-1000'},
      );
      expect(badRange.statusCode, 416);

      final Uri badTokenUri = uri.replace(pathSegments: <String>['stream', 'wrong', '1', 'episode.mp4']);
      final http.Response forbidden = await http.get(badTokenUri);
      expect(forbidden.statusCode, 403);
    });
  });

  group('DartTorrentEngine', () {
    test('parses local .torrent file, lists files, updates priorities, and registers stream', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp('anisere_torrent_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final File torrentFile = File('${tempDir.path}${Platform.pathSeparator}sample.torrent');
      final Uint8List fakePieceHash = Uint8List.fromList(sha1.convert(utf8.encode('piece0')).bytes);
      final Map<String, dynamic> torrentMap = <String, dynamic>{
        'info': <String, dynamic>{
          'name': 'SampleShow',
          'piece length': 16384,
          'pieces': fakePieceHash,
          'files': <Map<String, dynamic>>[
            <String, dynamic>{
              'length': 1024,
              'path': <String>['readme.txt'],
            },
            <String, dynamic>{
              'length': 8192,
              'path': <String>['SampleShow.S01E01.mkv'],
            },
            <String, dynamic>{
              'length': 512,
              'path': <String>['SampleShow.S01E01.srt'],
            },
          ],
        },
      };
      await torrentFile.writeAsBytes(encode(torrentMap));

      final DartTorrentEngine engine = DartTorrentEngine(
        saveDirectoryPath: '${tempDir.path}${Platform.pathSeparator}downloads',
        enableNetworkTrackers: false,
      );
      addTearDown(engine.dispose);

      await engine.ensureInitialized();
      final int id = engine.addTorrentFile(torrentFile.path);

      final List<TorrentFileEntry> files = engine.files(id);
      expect(files.length, 3);
      expect(files[1].isStreamable, isTrue);
      expect(files[2].isSubtitle, isTrue);

      engine.setFilePriority(id, 0, TorrentFilePriority.skip);
      expect(engine.files(id)[0].priority, TorrentFilePriority.skip);

      final TorrentStreamStatus stream = engine.startStream(id);
      expect(stream.fileIndex, 1);
      expect(stream.url, startsWith('http://127.0.0.1:'));

      engine.seekStream(stream.streamId, 2048);
      engine.pause(id);
      expect(engine.torrents[id]?.isPaused, isTrue);
      engine.resume(id);
      expect(engine.torrents[id]?.isPaused, isFalse);

      engine.stopStream(stream.streamId);
      expect(engine.streams, isEmpty);
      engine.remove(id);
      expect(engine.torrents, isEmpty);
    });
  });
}
