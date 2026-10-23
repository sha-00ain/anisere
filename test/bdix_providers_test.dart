import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/data/bdix_prober.dart';
import 'package:anisere/features/bdix/data/bdix_storage.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemoryStorage implements BdixStorage {
  String? value;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String newValue) async {
    value = newValue;
    writes++;
  }
}

ProviderContainer _container(
  _MemoryStorage storage, {
  Future<List<BdixServer>> Function()? seed,
  BdixProber? prober,
}) {
  final ProviderContainer container = ProviderContainer(
    overrides: [
      bdixStorageProvider.overrideWithValue(storage),
      bdixSeedProvider.overrideWithValue(seed ?? () async => const <BdixServer>[]),
      if (prober != null) bdixProberProvider.overrideWithValue(prober),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

BdixServer _server(String host, {String? name}) {
  return BdixServer.tryCreate(name: name ?? host, url: host)!;
}

void main() {
  test('the first run is filled from the seed list and saved', () async {
    final _MemoryStorage storage = _MemoryStorage();
    final ProviderContainer container =
        _container(storage, seed: () async => <BdixServer>[_server('10.0.0.1')]);

    final List<BdixServer> servers = await container.read(bdixServersProvider.future);

    expect(servers.single.baseUrl, 'http://10.0.0.1/');
    expect(storage.value, contains('http://10.0.0.1/'));
    expect(storage.writes, 1);
  });

  test('later runs load the saved list and ignore the seed', () async {
    final _MemoryStorage storage = _MemoryStorage()
      ..value = encodeServers(<BdixServer>[_server('10.0.0.7')]);
    int seedCalls = 0;
    final ProviderContainer container = _container(
      storage,
      seed: () async {
        seedCalls++;
        return <BdixServer>[_server('10.0.0.1')];
      },
    );

    final List<BdixServer> servers = await container.read(bdixServersProvider.future);

    expect(servers.single.baseUrl, 'http://10.0.0.7/');
    expect(seedCalls, 0);
  });

  test('add, addAll, setEnabled and remove update the list and the saved copy', () async {
    final _MemoryStorage storage = _MemoryStorage();
    final ProviderContainer container = _container(storage);
    await container.read(bdixServersProvider.future);
    final BdixServers notifier = container.read(bdixServersProvider.notifier);
    final BdixServer a = _server('10.0.0.1');
    final BdixServer b = _server('10.0.0.2');

    expect(await notifier.add(a), isTrue);
    expect(await notifier.add(a), isFalse);
    expect(await notifier.addAll(<BdixServer>[a, b]), 1);
    expect(container.read(bdixServersProvider).value!.length, 2);

    await notifier.setEnabled(a.id, false);
    expect(container.read(bdixServersProvider).value!.first.enabled, isFalse);
    expect(decodeServers(storage.value!).first.enabled, isFalse);

    await notifier.remove(b.id);
    expect(container.read(bdixServersProvider).value!.map((BdixServer s) => s.id), <String>[a.id]);
    expect(decodeServers(storage.value!).length, 1);
  });

  test('refresh probes the enabled servers and summarises the result', () async {
    final _MemoryStorage storage = _MemoryStorage()
      ..value = encodeServers(<BdixServer>[
        _server('10.0.0.1'),
        _server('10.0.0.2'),
        _server('10.0.0.3').copyWith(enabled: false),
      ]);
    final BdixProber prober = BdixProber(
      client: MockClient((http.Request request) async => http.Response('ok', 200)),
      connect: (String host, int port, Duration timeout) async {
        return host == '10.0.0.1' ? const Duration(milliseconds: 8) : null;
      },
    );
    final ProviderContainer container = _container(storage, prober: prober);

    await container.read(bdixHealthProvider.notifier).refresh();
    final BdixHealth health = container.read(bdixHealthProvider);

    expect(health.checking, isFalse);
    expect(health.lastChecked, isNotNull);
    expect(health.results.length, 2);
    expect(health.reachableCount, 1);
    expect(health.fastestMs, 8);
    expect(health.results['http://10.0.0.1/']!.reachable, isTrue);
    expect(health.results['http://10.0.0.2/']!.reachable, isFalse);
  });

  test('ensureFresh does not probe again within five minutes', () async {
    final _MemoryStorage storage = _MemoryStorage()
      ..value = encodeServers(<BdixServer>[_server('10.0.0.1')]);
    int connects = 0;
    final BdixProber prober = BdixProber(
      client: MockClient((http.Request request) async => http.Response('ok', 200)),
      connect: (String host, int port, Duration timeout) async {
        connects++;
        return const Duration(milliseconds: 2);
      },
    );
    final ProviderContainer container = _container(storage, prober: prober);
    final BdixHealthNotifier notifier = container.read(bdixHealthProvider.notifier);

    await notifier.refresh();
    final int afterFirst = connects;
    await notifier.ensureFresh();

    expect(afterFirst, greaterThan(0));
    expect(connects, afterFirst);
  });

  test('refresh with no enabled servers clears the results', () async {
    final _MemoryStorage storage = _MemoryStorage()
      ..value = encodeServers(<BdixServer>[_server('10.0.0.1').copyWith(enabled: false)]);
    final ProviderContainer container = _container(storage);

    await container.read(bdixHealthProvider.notifier).refresh();
    final BdixHealth health = container.read(bdixHealthProvider);

    expect(health.results, isEmpty);
    expect(health.lastChecked, isNotNull);
    expect(health.fastestMs, isNull);
  });
}
