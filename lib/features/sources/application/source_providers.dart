import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/domain/bdix_probe_result.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/bdix_source.dart';
import 'package:anisere/features/sources/data/internet_archive_service.dart';
import 'package:anisere/features/sources/data/internet_archive_source.dart';
import 'package:anisere/features/sources/data/template_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

Future<BdixRouteResult> _routeBdix(Ref ref, MediaModel media) async {
  await ref.read(bdixHealthProvider.notifier).ensureFresh();
  final List<BdixServer> servers = await ref.read(bdixServersProvider.future);
  final Map<String, BdixProbeResult> health = ref.read(bdixHealthProvider).results;
  return ref.read(bdixRouterProvider).route(
        servers: servers,
        health: health,
        titles: <String>[media.title, ...media.altTitles],
        year: media.year,
      );
}

/// THE SOURCE REGISTRY. Every source the player can use is listed here.
/// To add a source, write a `SourceProvider` and add one line to the list below
/// (see docs/ADDING_SOURCES.md). Sources from `assets/custom_sources.json` are added too.
final FutureProvider<List<SourceProvider>> sourceProvidersProvider =
    FutureProvider<List<SourceProvider>>((Ref ref) async {
  final http.Client client = ref.watch(httpClientProvider);
  final List<SourceProvider> custom = await loadCustomSources(client);
  return <SourceProvider>[
    BdixSourceProvider(route: (MediaModel media) => _routeBdix(ref, media)),
    InternetArchiveSourceProvider(service: InternetArchiveService(client: client)),
    // <- add your own SourceProvider here
    ...custom,
  ];
});
