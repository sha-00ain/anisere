import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/data/libtorrent_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the placeholder engine refuses to start with a clear message', () async {
    final LibtorrentEngine engine = LibtorrentEngine();

    await expectLater(
      engine.ensureInitialized(),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.message,
          'message',
          LibtorrentEngine.unavailableMessage,
        ),
      ),
    );
  });

  test('the placeholder engine reports nothing and does not crash on cleanup', () async {
    final LibtorrentEngine engine = LibtorrentEngine();

    expect(engine.torrents, isEmpty);
    expect(engine.streams, isEmpty);
    expect(engine.files(1), isEmpty);
    expect(await engine.torrentUpdates.isEmpty, isTrue);
    engine
      ..pause(1)
      ..resume(1)
      ..remove(1)
      ..stopStream(1);
    await engine.dispose();
  });
}
