import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:anisere/features/bdix/data/bdix_list_loader.dart';
import 'package:anisere/features/bdix/data/bdix_prober.dart';
import 'package:anisere/features/bdix/data/bdix_router.dart';
import 'package:anisere/features/bdix/data/bdix_scanner.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/data/bdix_storage.dart';
import 'package:anisere/features/bdix/data/media_server_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';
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

final Provider<MediaServerSearcher> bdixMediaSearcherProvider =
    Provider<MediaServerSearcher>((Ref ref) {
  return MediaServerSearcher(client: ref.watch(httpClientProvider));
});

final Provider<BdixRouter> bdixRouterProvider = Provider<BdixRouter>((Ref ref) {
  return BdixRouter(
    searcher: ref.watch(bdixSearcherProvider),
    mediaSearcher: ref.watch(bdixMediaSearcherProvider),
  );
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
    // The server list changed, so earlier search results may be out of date.
    ref.read(bdixPrefetcherProvider).clear();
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

  /// Downloads the folder listings of the reachable servers in the background so searches are
  /// instant afterwards. Never throws.
  Future<void> warmUp() async {
    try {
      final List<BdixServer> servers = await ref.read(bdixServersProvider.future);
      final BdixSearcher searcher = ref.read(bdixSearcherProvider);
      final List<BdixServer> reachable = servers
          .where(
            (BdixServer s) =>
                s.enabled &&
                s.kind == BdixKind.listing &&
                (state.results[s.id]?.reachable ?? false),
          )
          .toList();
      await Future.wait(reachable.map(searcher.warmUp));
    } catch (_) {
      // Warming up is only an optimisation.
    }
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

class _PrefetchEntry {
  const _PrefetchEntry(this.time, this.result);

  final DateTime time;
  final Future<BdixRouteResult> result;
}

/// Looks for a title on the BDIX servers and remembers the answer for a few minutes.
///
/// [prefetch] starts the search early (when search results or a title page appear), so that by
/// the time the user taps Watch the answer is already there. A search that is still running is
/// shared, never started twice.
class BdixPrefetcher {
  BdixPrefetcher({
    required this.run,
    this.ttl = const Duration(minutes: 10),
    this.maxParallel = 2,
  });

  /// Does the real search.
  final Future<BdixRouteResult> Function(MediaModel media) run;
  final Duration ttl;

  /// How many background searches may run at once (prefetching is only an optimisation).
  final int maxParallel;

  final Map<String, _PrefetchEntry> _entries = <String, _PrefetchEntry>{};
  int _running = 0;

  bool _isFresh(String key) {
    final _PrefetchEntry? entry = _entries[key];
    return entry != null && DateTime.now().difference(entry.time) < ttl;
  }

  /// The answer for [media]: the remembered one, the one being searched now, or a new search.
  Future<BdixRouteResult> route(MediaModel media) {
    final String key = media.uid;
    if (_isFresh(key)) {
      return _entries[key]!.result;
    }
    final Future<BdixRouteResult> result = run(media);
    if (_entries.length >= 60) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = _PrefetchEntry(DateTime.now(), result);
    // A failed search must not be remembered.
    result.then<void>((BdixRouteResult value) {}, onError: (Object error) {
      if (identical(_entries[key]?.result, result)) {
        _entries.remove(key);
      }
    });
    return result;
  }

  /// Starts searching for [media] in the background. Does nothing when the answer is already
  /// there, or when [maxParallel] searches are running.
  void prefetch(MediaModel media) {
    if (_isFresh(media.uid) || _running >= maxParallel) {
      return;
    }
    _running++;
    route(media).then<void>((BdixRouteResult value) {}, onError: (Object error) {}).whenComplete(() {
      _running--;
    });
  }

  /// Forgets every remembered answer.
  void clear() => _entries.clear();
}

Future<BdixRouteResult> _searchNow(Ref ref, MediaModel media) async {
  await ref.read(bdixHealthProvider.notifier).ensureFresh();
  final List<BdixServer> servers = await ref.read(bdixServersProvider.future);
  final Map<String, BdixProbeResult> health = ref.read(bdixHealthProvider).results;
  return ref.read(bdixRouterProvider).route(
        servers: servers,
        health: health,
        // "One Piece Episode 3" must be searched as "One Piece": folders do not have the episode.
        titles: <String>{baseTitle(media.title), ...media.altTitles}.toList(),
        year: media.year,
        // Use the answers of the fast servers after 5 seconds, do not wait for slow ones.
        deadline: const Duration(seconds: 25),
      );
}

final Provider<BdixPrefetcher> bdixPrefetcherProvider = Provider<BdixPrefetcher>((Ref ref) {
  return BdixPrefetcher(run: (MediaModel media) => _searchNow(ref, media));
});
