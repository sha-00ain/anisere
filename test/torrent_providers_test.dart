import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/application/torrent_providers.dart';
import 'package:anisere/features/torrent/domain/torrent_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_torrent_engine.dart';

ProviderContainer _container(
  FakeTorrentEngine engine, {
  Future<String> Function(Uri uri)? fetcher,
}) {
  final ProviderContainer container = ProviderContainer(
    overrides: [
      torrentEngineProvider.overrideWithValue(engine),
      if (fetcher != null) torrentFileFetcherProvider.overrideWithValue(fetcher),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  final String magnet = 'magnet:?xt=urn:btih:${'a' * 40}&dn=Demo';

  test('addSource starts the engine and adds a magnet link', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine();
    final ProviderContainer container = _container(engine);

    final int id = await container.read(torrentsProvider.notifier).addSource(' $magnet ');

    expect(engine.calls, <String>['init', 'addMagnet']);
    final List<TorrentStatus> torrents = container.read(torrentsProvider);
    expect(torrents.single.id, id);
    expect(torrents.single.name, 'Demo');
  });

  test('addSource rejects text that is not a magnet or a link, without starting the engine', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine();
    final ProviderContainer container = _container(engine);

    await expectLater(
      container.read(torrentsProvider.notifier).addSource('hello'),
      throwsA(isA<ApiException>()),
    );

    expect(engine.calls, isEmpty);
  });

  test('addSource downloads a .torrent link and adds the file', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine();
    Uri? fetched;
    final ProviderContainer container = _container(
      engine,
      fetcher: (Uri uri) async {
        fetched = uri;
        return '/tmp/demo.torrent';
      },
    );

    await container.read(torrentsProvider.notifier).addSource('https://example.com/demo.torrent');

    expect(fetched?.host, 'example.com');
    expect(engine.calls, contains('addTorrentFile:/tmp/demo.torrent'));
  });

  test('addSource turns a start-up failure into a friendly message', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine()..initError = StateError('no library');
    final ProviderContainer container = _container(engine);

    await expectLater(
      container.read(torrentsProvider.notifier).addSource(magnet),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.message,
          'message',
          'The torrent engine could not start on this device.',
        ),
      ),
    );
  });

  test('pause, resume and remove reach the engine and the list', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine();
    final ProviderContainer container = _container(engine);
    final TorrentsNotifier notifier = container.read(torrentsProvider.notifier);
    final int id = await notifier.addSource(magnet);

    notifier.pause(id);
    notifier.resume(id);
    notifier.remove(id);

    expect(engine.calls, containsAllInOrder(<String>['pause:$id', 'resume:$id', 'remove:$id']));
    expect(container.read(torrentsProvider), isEmpty);
  });

  test('updates from the engine reach the list', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine();
    final ProviderContainer container = _container(engine);
    final int id = await container.read(torrentsProvider.notifier).addSource(magnet);

    engine.torrentMap[id] = engine.torrentMap[id]!.copyWith(progress: 0.5, peers: 7);
    engine.emitTorrents();
    await Future<void>.delayed(Duration.zero);

    final TorrentStatus status = container.read(torrentsProvider).single;
    expect(status.progress, 0.5);
    expect(status.peers, 7);
  });

  test('addSource passes on a clear message from the engine unchanged', () async {
    final FakeTorrentEngine engine = FakeTorrentEngine()
      ..initError = const ApiException('Not included in this build.');
    final ProviderContainer container = _container(engine);

    await expectLater(
      container.read(torrentsProvider.notifier).addSource(magnet),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.message,
          'message',
          'Not included in this build.',
        ),
      ),
    );
  });
}
