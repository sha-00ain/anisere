import 'package:anisere/core/utils/natural_compare.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';

/// One playable file found on a BDIX server.
class BdixMatch {
  const BdixMatch({
    required this.server,
    required this.label,
    required this.url,
    required this.score,
    this.latencyMs,
  });

  final BdixServer server;

  /// Path of the file on the server, e.g. `Movies/The Matrix (1999)/The.Matrix.mkv`.
  final String label;
  final String url;

  /// How well the folder or file name matched the title (0 to 1).
  final double score;
  final int? latencyMs;

  String get fileName => label.split('/').last;
}

/// Best match first, then the faster server, then natural file order (episode 2 before 10).
int compareMatches(BdixMatch a, BdixMatch b) {
  final int byScore = b.score.compareTo(a.score);
  if (byScore != 0) {
    return byScore;
  }
  final int byLatency = (a.latencyMs ?? 1 << 30).compareTo(b.latencyMs ?? 1 << 30);
  if (byLatency != 0) {
    return byLatency;
  }
  return naturalCompare(a.label, b.label);
}

enum BdixFallbackReason {
  noServers('No BDIX servers are set up.'),
  unreachable('No BDIX server is reachable right now.'),
  noMatch('This title was not found on your BDIX servers.');

  const BdixFallbackReason(this.message);

  final String message;
}

class BdixRouteResult {
  const BdixRouteResult({
    required this.matches,
    required this.checkedServers,
    required this.reachableServers,
    this.fallbackReason,
  });

  final List<BdixMatch> matches;
  final int checkedServers;
  final int reachableServers;
  final BdixFallbackReason? fallbackReason;

  /// True when nothing playable was found, so playback should go to the online route.
  bool get useFallback => matches.isEmpty;
}
