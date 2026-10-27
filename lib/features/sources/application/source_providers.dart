import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/bdix_source.dart';
import 'package:anisere/features/sources/data/internet_archive_service.dart';
import 'package:anisere/features/sources/data/internet_archive_source.dart';
import 'package:anisere/features/sources/data/template_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// THE SOURCE REGISTRY. Every source the player can use is listed here.
/// To add a source, write a `SourceProvider` and add one line to the list below
/// (see docs/ADDING_SOURCES.md). Sources from `assets/custom_sources.json` are added too.
final FutureProvider<List<SourceProvider>> sourceProvidersProvider =
    FutureProvider<List<SourceProvider>>((Ref ref) async {
  final http.Client client = ref.watch(httpClientProvider);
  final List<SourceProvider> custom = await loadCustomSources(client);
  return <SourceProvider>[
    BdixSourceProvider(route: (MediaModel media) => ref.read(bdixPrefetcherProvider).route(media)),
    InternetArchiveSourceProvider(service: InternetArchiveService(client: client)),
    // <- add your own SourceProvider here
    ...custom,
  ];
});
