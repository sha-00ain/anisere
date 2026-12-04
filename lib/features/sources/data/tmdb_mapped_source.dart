import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/tmdb_anime_mapper.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

/// Lets a TMDB embed server ([inner]) play anime too. Titles that already have a TMDB id go
/// straight to [inner]; anime from AniList, Jikan or Kitsu are first matched to a TMDB record.
class TmdbMappedSource extends SourceProvider {
  const TmdbMappedSource({required this.inner, required this.mapper});

  final SourceProvider inner;
  final TmdbAnimeMapper mapper;

  @override
  String get id => inner.id;

  @override
  String get name => inner.name;

  @override
  int get priority => inner.priority;

  @override
  bool get instant => inner.instant;

  // The title lookup is one quick TMDB search, shared by all servers.
  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  bool supports(MediaModel media) => inner.supports(media) || TmdbAnimeMapper.needsMapping(media);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    if (inner.supports(media)) {
      return inner.resolve(media);
    }
    final MediaModel? mapped = await mapper.map(media);
    if (mapped == null) {
      return const <SourceStream>[];
    }
    return inner.resolve(mapped);
  }
}
