import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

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
  int get priority => 10;

  // Checks the server list and then searches several servers.
  @override
  Duration get timeout => const Duration(seconds: 15);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final BdixRouteResult result = await route(media);
    if (result.useFallback) {
      throw ApiException(result.fallbackReason?.message ?? 'Not found on BDIX.');
    }
    return <SourceStream>[
      for (final BdixMatch match in result.matches.take(200))
        SourceStream(label: '${match.fileName} • ${match.server.name}', url: match.url),
    ];
  }
}
