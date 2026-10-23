import 'package:anisere/core/utils/task_pool.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';

/// Picks where to play from: searches the reachable BDIX servers (fastest first) and reports
/// when nothing was found, so the caller can fall back to online streaming.
class BdixRouter {
  BdixRouter({required this.searcher, this.searchConcurrency = 3});

  final BdixSearcher searcher;
  final int searchConcurrency;

  Future<BdixRouteResult> route({
    required List<BdixServer> servers,
    required Map<String, BdixProbeResult> health,
    required List<String> titles,
    int? year,
  }) async {
    final List<BdixServer> enabled = servers.where((BdixServer s) => s.enabled).toList();
    if (enabled.isEmpty) {
      return const BdixRouteResult(
        matches: <BdixMatch>[],
        checkedServers: 0,
        reachableServers: 0,
        fallbackReason: BdixFallbackReason.noServers,
      );
    }

    final List<BdixServer> reachable =
        enabled.where((BdixServer s) => health[s.id]?.reachable ?? false).toList()
          ..sort((BdixServer a, BdixServer b) {
            return (health[a.id]?.latencyMs ?? 1 << 30).compareTo(health[b.id]?.latencyMs ?? 1 << 30);
          });
    if (reachable.isEmpty) {
      return BdixRouteResult(
        matches: const <BdixMatch>[],
        checkedServers: enabled.length,
        reachableServers: 0,
        fallbackReason: BdixFallbackReason.unreachable,
      );
    }

    final List<List<BdixMatch>> perServer = await runPooled<BdixServer, List<BdixMatch>>(
      reachable,
      searchConcurrency,
      (BdixServer server) => searcher.search(
        server,
        titles: titles,
        year: year,
        latencyMs: health[server.id]?.latencyMs,
      ),
    );
    final List<BdixMatch> all = <BdixMatch>[
      for (final List<BdixMatch> matches in perServer) ...matches,
    ]..sort(compareMatches);

    return BdixRouteResult(
      matches: all,
      checkedServers: enabled.length,
      reachableServers: reachable.length,
      fallbackReason: all.isEmpty ? BdixFallbackReason.noMatch : null,
    );
  }
}
