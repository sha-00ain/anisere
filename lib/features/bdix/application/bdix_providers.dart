import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:anisere/features/bdix/data/bdix_list_loader.dart';
import 'package:anisere/features/bdix/data/bdix_prober.dart';
import 'package:anisere/features/bdix/data/bdix_router.dart';
import 'package:anisere/features/bdix/data/bdix_scanner.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/data/bdix_storage.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final Provider<BdixStorage> bdixStorageProvider =
    Provider<BdixStorage>((Ref ref) => PrefsBdixStorage());

/// Loads the servers shipped with the app. Overridden in tests.
final Provider<Future<List<BdixServer>> Function()> bdixSeedProvider =
    Provider<Future<List<BdixServer>> Function()>((Ref ref) => loadSeedServers);

/// Loads the built-in list of known server addresses. Overridden in tests.
final Provider<Future<List<CatalogCandidate>> Function()> bdixCatalogLoaderProvider =
    Provider<Future<List<CatalogCandidate>> Function()>((Ref ref) => loadCatalog);

final Provider<BdixProber> bdixProberProvider = Provider<BdixProber>((Ref ref) {
  return BdixProber(client: ref.watch(httpClientProvider));
});

final Provider<BdixScanner> bdixScannerProvider = Provider<BdixScanner>((Ref ref) {
  return BdixScanner(client: ref.watch(httpClientProvider));
});

final Provider<BdixSearcher> bdixSearcherProvider = Provider<BdixSearcher>((Ref ref) {
  return BdixSearcher(client: ref.watch(httpClientProvider));
});

final Provider<BdixRouter> bdixRouterProvider = Provider<BdixRouter>((Ref ref) {
  return BdixRouter(searcher: ref.watch(bdixSearcherProvider));
});

/// The saved server list. On first run it is filled from the servers shipped with the app.
class BdixServers extends AsyncNotifier<List<BdixServer>> {
  @override
  Future<List<BdixServer>> build() async {
    final BdixStorage storage = ref.read(bdixStorageProvider);
    final String? raw = await storage.read();
    if (raw != null) {
      return decodeServers(raw);
    }
    final List<BdixServer> seeded = await ref.read(bdixSeedProvider)();
    await storage.write(encodeServers(seeded));
    return seeded;
  }

  Future<void> _save(List<BdixServer> servers) async {
    state = AsyncData<List<BdixServer>>(servers);
    await ref.read(bdixStorageProvider).write(encodeServers(servers));
  }

  /// Adds [server]. Returns false when a server with the same address already exists.
  Future<bool> add(BdixServer server) async {
    final List<BdixServer> current = await future;
    if (current.any((BdixServer s) => s.id == server.id)) {
      return false;
    }
    await _save(<BdixServer>[...current, server]);
    return true;
  }

  /// Adds every server that is not in the list yet. Returns how many were added.
  Future<int> addAll(Iterable<BdixServer> servers) async {
    final List<BdixServer> current = await future;
    final Set<String> known = current.map((BdixServer s) => s.id).toSet();
    final List<BdixServer> fresh = <BdixServer>[];
    for (final BdixServer server in servers) {
      if (known.add(server.id)) {
        fresh.add(server);
      }
    }
    if (fresh.isNotEmpty) {
      await _save(<BdixServer>[...current, ...fresh]);
    }
    return fresh.length;
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final List<BdixServer> current = await future;
    await _save(<BdixServer>[
      for (final BdixServer server in current)
        if (server.id == id) server.copyWith(enabled: enabled) else server,
    ]);
  }

  Future<void> remove(String id) async {
    final List<BdixServer> current = await future;
    await _save(<BdixServer>[
      for (final BdixServer server in current)
        if (server.id != id) server,
    ]);
  }
}

final AsyncNotifierProvider<BdixServers, List<BdixServer>> bdixServersProvider =
    AsyncNotifierProvider<BdixServers, List<BdixServer>>(BdixServers.new);

/// Latest reachability and latency of the enabled servers.
class BdixHealth {
  const BdixHealth({
    this.results = const <String, BdixProbeResult>{},
    this.checking = false,
    this.lastChecked,
  });

  final Map<String, BdixProbeResult> results;
  final bool checking;
  final DateTime? lastChecked;

  int get reachableCount => results.values.where((BdixProbeResult r) => r.reachable).length;

  /// Latency of the fastest reachable server, or null when none is reachable.
  int? get fastestMs {
    int? best;
    for (final BdixProbeResult result in results.values) {
      final int? ms = result.latencyMs;
      if (result.reachable && ms != null && (best == null || ms < best)) {
        best = ms;
      }
    }
    return best;
  }

  BdixHealth copyWith({
    Map<String, BdixProbeResult>? results,
    bool? checking,
    DateTime? lastChecked,
  }) {
    return BdixHealth(
      results: results ?? this.results,
      checking: checking ?? this.checking,
      lastChecked: lastChecked ?? this.lastChecked,
    );
  }
}

/// Checks the servers in the background (at app start and on demand).
class BdixHealthNotifier extends Notifier<BdixHealth> {
  static const Duration staleAfter = Duration(minutes: 5);

  Future<void>? _running;

  @override
  BdixHealth build() => const BdixHealth();

  /// Probes all enabled servers. Calls made while a check is running share that check.
  Future<void> refresh() {
    final Future<void>? running = _running;
    if (running != null) {
      return running;
    }
    final Future<void> run = _refresh().whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  /// Probes only when the last check is older than [staleAfter].
  Future<void> ensureFresh() {
    final DateTime? last = state.lastChecked;
    if (last != null && DateTime.now().difference(last) < staleAfter) {
      return Future<void>.value();
    }
    return refresh();
  }

  Future<void> _refresh() async {
    try {
      final List<BdixServer> servers = await ref.read(bdixServersProvider.future);
      final List<BdixServer> enabled = servers.where((BdixServer s) => s.enabled).toList();
      if (enabled.isEmpty) {
        state = BdixHealth(lastChecked: DateTime.now());
        return;
      }
      state = state.copyWith(checking: true);
      final List<BdixProbeResult> results = await ref.read(bdixProberProvider).probeAll(enabled);
      state = BdixHealth(
        results: <String, BdixProbeResult>{
          for (final BdixProbeResult result in results) result.serverId: result,
        },
        lastChecked: DateTime.now(),
      );
    } catch (_) {
      state = state.copyWith(checking: false);
    }
  }
}

final NotifierProvider<BdixHealthNotifier, BdixHealth> bdixHealthProvider =
    NotifierProvider<BdixHealthNotifier, BdixHealth>(BdixHealthNotifier.new);
