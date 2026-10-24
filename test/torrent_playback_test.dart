import 'dart:async';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/application/torrent_playback.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_torrent_engine.dart';

void main() {
  final String magnet = 'magnet:?xt=urn:btih:${'a' * 40}&dn=Demo';
  late FakeTorrentEngine engine;
  late TorrentPlayback playback;

  setUp(() {
    engine = FakeTorrentEngine();
    playback = TorrentPlayback(engine, pollInterval: const Duration(milliseconds: 1));
  });

  test('waitForMetadata returns once the file list is known', () async {
    final int id = engine.addMagnet(magnet);
    final List<int> seenPeers = <int>[];
    Timer(const Duration(milliseconds: 15), () {
      engine.torrentMap[id] = engine.torrentMap[id]!.copyWith(hasMetadata: true);
    });

    await playback.waitForMetadata(
      id,
      timeout: const Duration(seconds: 2),
      onStatus: (TorrentStatus status) => seenPeers.add(status.peers),
    );

    expect(engine.torrentMap[id]!.hasMetadata, isTrue);
    expect(seenPeers, isNotEmpty);
  });

  test('waitForMetadata gives up after the timeout', () async {
    final int id = engine.addMagnet(magnet);

    await expectLater(
      playback.waitForMetadata(id, timeout: const Duration(milliseconds: 20)),
      throwsA(isA<ApiException>()),
    );
  });

  test('waitForMetadata reports an engine error', () async {
    final int id = engine.addMagnet(magnet);
    engine.torrentMap[id] = engine.torrentMap[id]!.copyWith(error: 'disk full');

    await expectLater(
      playback.waitForMetadata(id, timeout: const Duration(seconds: 1)),
      throwsA(isA<ApiException>().having((ApiException e) => e.message, 'message', 'disk full')),
    );
  });

  test('waitForMetadata stops when cancelled', () async {
    final int id = engine.addMagnet(magnet);

    await expectLater(
      playback.waitForMetadata(id, isCancelled: () => true),
      throwsA(isA<ApiException>().having((ApiException e) => e.message, 'message', 'Cancelled.')),
    );
  });

  test('playableFiles keeps video files in natural order', () {
    final int id = engine.addMagnet(magnet);
    engine.fileMap[id] = const <TorrentFileEntry>[
      TorrentFileEntry(index: 0, name: 'Show.ep10.mkv', size: 10, isStreamable: true),
      TorrentFileEntry(index: 1, name: 'Show.ep2.mkv', size: 10, isStreamable: true),
      TorrentFileEntry(index: 2, name: 'readme.txt', size: 1, isStreamable: false),
      TorrentFileEntry(index: 3, name: 'Show.ep1.mkv', size: 10, isStreamable: true),
    ];

    final List<TorrentFileEntry> files = playback.playableFiles(id);

    expect(files.map((TorrentFileEntry f) => f.name), <String>[
      'Show.ep1.mkv',
      'Show.ep2.mkv',
      'Show.ep10.mkv',
    ]);
  });

  test('start and waitUntilReady hand back the local stream address', () async {
    final int id = engine.addMagnet(magnet);
    final TorrentStreamStatus started = playback.start(id, 3);
    final List<bool> readySeen = <bool>[];
    Timer(const Duration(milliseconds: 15), () => engine.markReady(started.streamId));

    final TorrentStreamStatus ready = await playback.waitUntilReady(
      started.streamId,
      timeout: const Duration(seconds: 2),
      onStatus: (TorrentStreamStatus status) => readySeen.add(status.isReady),
    );

    expect(engine.calls, contains('startStream:$id:3'));
    expect(ready.isReady, isTrue);
    expect(ready.url, startsWith('http://127.0.0.1:'));
    expect(readySeen, isNotEmpty);
  });

  test('waitUntilReady gives up after the timeout', () async {
    final int id = engine.addMagnet(magnet);
    final TorrentStreamStatus started = playback.start(id, 0);

    await expectLater(
      playback.waitUntilReady(started.streamId, timeout: const Duration(milliseconds: 20)),
      throwsA(isA<ApiException>()),
    );
  });
}
