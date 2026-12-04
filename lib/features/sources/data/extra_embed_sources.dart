import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

/// An embedded player page that is opened from a TMDB id with a fixed address pattern.
///
/// `{id}` is the TMDB id; `{s}` and `{e}` are the season and episode. These pages are other
/// people's players: they can go down or change at any time. The player moves on to the next
/// server by itself when one does not load.
class TmdbPatternEmbedSource extends SourceProvider {
  const TmdbPatternEmbedSource({
    required this.id,
    required this.name,
    required this.priority,
    required this.movieUrl,
    required this.tvUrl,
  });

  @override
  final String id;

  @override
  final String name;

  @override
  final int priority;

  final String movieUrl;
  final String tvUrl;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb &&
      (media.type == MediaType.movie || media.type == MediaType.series);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    if (!supports(media)) {
      return const <SourceStream>[];
    }
    final bool movie = media.type == MediaType.movie;
    final int season = media.seasonNumber ?? 1;
    final int episode = media.episodeNumber ?? 1;
    final String url = (movie ? movieUrl : tvUrl)
        .replaceAll('{id}', '${media.sourceId}')
        .replaceAll('{s}', '$season')
        .replaceAll('{e}', '$episode');
    final String label = movie
        ? 'Movie'
        : 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
    return <SourceStream>[SourceStream(label: '$label • $name', url: url, isEmbed: true)];
  }
}

/// The extra embedded servers, after the five main ones.
const List<TmdbPatternEmbedSource> extraEmbedSources = <TmdbPatternEmbedSource>[
  TmdbPatternEmbedSource(
    id: 'vidsrc-cc',
    name: 'VidSrc.cc',
    priority: 16,
    movieUrl: 'https://vidsrc.cc/v2/embed/movie/{id}',
    tvUrl: 'https://vidsrc.cc/v2/embed/tv/{id}/{s}/{e}',
  ),
  TmdbPatternEmbedSource(
    id: 'vidsrc-to',
    name: 'VidSrc.to',
    priority: 18,
    movieUrl: 'https://vidsrc.to/embed/movie/{id}',
    tvUrl: 'https://vidsrc.to/embed/tv/{id}/{s}/{e}',
  ),
  TmdbPatternEmbedSource(
    id: 'embed-su',
    name: 'Embed.su',
    priority: 20,
    movieUrl: 'https://embed.su/embed/movie/{id}',
    tvUrl: 'https://embed.su/embed/tv/{id}/{s}/{e}',
  ),
  TmdbPatternEmbedSource(
    id: 'videasy',
    name: 'Videasy',
    priority: 22,
    movieUrl: 'https://player.videasy.net/movie/{id}',
    tvUrl: 'https://player.videasy.net/tv/{id}/{s}/{e}',
  ),
  TmdbPatternEmbedSource(
    id: 'autoembed',
    name: 'AutoEmbed',
    priority: 24,
    movieUrl: 'https://player.autoembed.cc/embed/movie/{id}',
    tvUrl: 'https://player.autoembed.cc/embed/tv/{id}/{s}/{e}',
  ),
  TmdbPatternEmbedSource(
    id: '2embed',
    name: '2Embed',
    priority: 26,
    movieUrl: 'https://www.2embed.cc/embed/{id}',
    tvUrl: 'https://www.2embed.cc/embedtv/{id}&s={s}&e={e}',
  ),
  TmdbPatternEmbedSource(
    id: 'moviesapi',
    name: 'MoviesAPI',
    priority: 28,
    movieUrl: 'https://moviesapi.club/movie/{id}',
    tvUrl: 'https://moviesapi.club/tv/{id}-{s}-{e}',
  ),
];
