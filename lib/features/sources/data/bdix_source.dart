import 'package:flutter/foundation.dart';
import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/features/bdix/data/media_filename_parser.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';

typedef BdixRoute = Future<BdixRouteResult> Function(MediaModel media);

/// Files found on your BDIX servers (fastest server first).
class BdixSourceProvider extends SourceProvider {
  const BdixSourceProvider({required this.route});

  final BdixRoute route;

  @override
  String get id => 'bdix';

  @override
  String get name => 'BDIX';

  @override
  // Searching servers is slow, so BDIX comes after the instant embed servers.
  int get priority => 70;

  // Checks the server list and then searches several servers.
  @override
  Duration get timeout => const Duration(seconds: 40);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final BdixRouteResult result = await route(media);
    if (result.useFallback) {
      throw ApiException(result.fallbackReason?.message ?? 'Not found on BDIX.');
    }
    // Matches are sorted best server first. The same file name on two servers is a mirror: if the
    // first one fails, the player tries the other server before it leaves BDIX.
    return <SourceStream>[
      for (final BdixMatch match in forEpisode(result.matches.take(200).toList(), media))
        SourceStream(
          label: '${match.fileName} • ${match.server.name}',
          url: match.url,
          headers: browserHeadersFor(match.server.baseUri),
          group: match.fileName.toLowerCase(),
          audio: detectAudio(match.fileName),
        ),
    ];
  }

  /// For a series or an anime, the files of the wanted episode first (a matched folder holds the
  /// whole show). When no file name says which episode it is, every file is kept.
  @visibleForTesting
  static List<BdixMatch> forEpisode(List<BdixMatch> matches, MediaModel media) {
    if (media.type == MediaType.movie ||
        (media.episodeNumber == null && media.seasonNumber == null)) {
      return matches;
    }
    final int episode = media.episodeNumber ?? 1;
    final int? season = media.seasonNumber;
    final List<BdixMatch> wanted = <BdixMatch>[
      for (final BdixMatch match in matches)
        if (_isEpisode(parseMediaFilename(match.fileName), season, episode)) match,
    ];
    return wanted.isEmpty ? matches : wanted;
  }

  static bool _isEpisode(ParsedMediaFilename parsed, int? season, int episode) {
    if (parsed.episode != episode) {
      return false;
    }
    return season == null || parsed.season == null || parsed.season == season;
  }
}
