import 'package:anisere/core/utils/task_pool.dart';
import 'package:anisere/features/bdix/data/bdix_searcher.dart';
import 'package:anisere/features/bdix/data/media_server_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';

/// Picks where to play from: searches the reachable BDIX servers (fastest first) and reports
/// when nothing was found, so the caller can fall back to online streaming.
class BdixRouter {
  BdixRouter({required this.searcher, this.mediaSearcher, this.searchConcurrency = 8});

  /// Reads folder listings (servers of kind [BdixKind.listing]).
  final BdixSearcher searcher;

  /// Uses the Jellyfin/Emby API (servers of kind [BdixKind.mediaServer]). Without it those
  /// servers are skipped.
  final MediaServerSearcher? mediaSearcher;
  final int searchConcurrency;

  Future<BdixRouteResult> route({
    required List<BdixServer> servers,
    required Map<String, BdixProbeResult> health,
    required List<String> titles,
    int? year,
    Duration? deadline,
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

    // Servers are searched in parallel. Results are collected as each server finishes, so that
    // with a [deadline] the answers that are already in can be used while slow servers go on.
    final MediaServerSearcher? media = mediaSearcher;
    final List<List<BdixMatch>> finished = <List<BdixMatch>>[];
    final Future<List<bool>> everything = runPooled<BdixServer, bool>(
      reachable,
      searchConcurrency,
      (BdixServer server) async {
        final int? latency = health[server.id]?.latencyMs;
        if (server.kind == BdixKind.mediaServer) {
          if (media != null) {
            finished.add(await media.search(server, titles: titles, year: year, latencyMs: latency));
          }
        } else {
          finished.add(await searcher.search(server, titles: titles, year: year, latencyMs: latency));
        }
        return true;
      },
    );
    // Searches that finish after the deadline must never end in an unhandled error.
    everything.then<void>((List<bool> value) {}, onError: (Object error) {});
    if (deadline == null) {
      await everything;
    } else {
      await Future.any(<Future<Object?>>[everything, Future<Object?>.delayed(deadline)]);
    }
    final List<BdixMatch> all = <BdixMatch>[
      for (final List<BdixMatch> matches in List<List<BdixMatch>>.of(finished)) ...matches,
    ]..sort(compareMatches);

    return BdixRouteResult(
      matches: all,
      checkedServers: enabled.length,
      reachableServers: reachable.length,
      fallbackReason: all.isEmpty ? BdixFallbackReason.noMatch : null,
    );
  }
}
