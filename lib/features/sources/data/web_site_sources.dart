import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';

/// A streaming website that opens on its search page for the title, inside the player area.
/// The user picks the result and plays it there. It is never opened by itself (see
/// [SourceProvider.manualOnly]) because it needs a click on the site.
class WebSiteSource extends SourceProvider {
  const WebSiteSource({
    required this.id,
    required this.name,
    required this.searchUrl,
    this.animeOnly = false,
  });

  @override
  final String id;

  @override
  final String name;

  /// The search address; `{q}` is the title.
  final String searchUrl;
  final bool animeOnly;

  @override
  int get priority => 60;

  @override
  bool get instant => true;

  @override
  bool get manualOnly => true;

  @override
  bool supports(MediaModel media) => !animeOnly || media.type == MediaType.anime;

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final String title = baseTitle(media.title);
    final String url = searchUrl.replaceAll('{q}', Uri.encodeQueryComponent(title));
    return <SourceStream>[SourceStream(label: '$name • search "$title"', url: url, isEmbed: true)];
  }
}

/// MovieBox and HiAnime, from the project's provider catalog.
const List<WebSiteSource> webSiteSources = <WebSiteSource>[
  WebSiteSource(
    id: 'moviebox-site',
    name: 'MovieBox',
    searchUrl: 'https://moviebox.ph/web/searchResult?keyword={q}',
  ),
  WebSiteSource(
    id: 'hianime-site',
    name: 'HiAnime',
    searchUrl: 'https://hianime.dk/search?keyword={q}',
  ),
];
