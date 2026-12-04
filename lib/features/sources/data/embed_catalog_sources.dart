import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/source_models.dart';

/// VidNest exposes an embed page identified by a TMDB movie/TV id or AniList anime id.
/// This is an embedded player page, not a direct HLS/MP4 address.
class VidNestSourceProvider extends SourceProvider {
  const VidNestSourceProvider();

  @override
  String get id => 'vidnest';

  @override
  String get name => 'VidNest';

  @override
  int get priority => 30;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      (media.source == MetadataSource.tmdb &&
          (media.type == MediaType.movie || media.type == MediaType.series)) ||
      (media.source == MetadataSource.anilist && media.type == MediaType.anime);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final int episode = media.episodeNumber ?? 1;
    late final String path;
    late final String label;

    if (media.source == MetadataSource.tmdb && media.type == MediaType.movie) {
      path = '/movie/${media.sourceId}';
      label = 'Movie';
    } else if (media.source == MetadataSource.tmdb && media.type == MediaType.series) {
      final int season = media.seasonNumber ?? 1;
      path = '/tv/${media.sourceId}/$season/$episode';
      label = 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
    } else if (media.source == MetadataSource.anilist && media.type == MediaType.anime) {
      // Anime has both audios: the player shows a SUB / DUB switch.
      return <SourceStream>[
        for (final String audio in const <String>['sub', 'dub'])
          SourceStream(
            label: 'Episode $episode • ${audio == 'sub' ? 'Sub' : 'Dub'} • VidNest',
            url: Uri.https('vidnest.fun', '/anime/${media.sourceId}/$episode/$audio').toString(),
            isEmbed: true,
            audio: audio,
          ),
      ];
    } else {
      return const <SourceStream>[];
    }

    return <SourceStream>[
      SourceStream(
        label: '$label • VidNest',
        url: Uri.https('vidnest.fun', path).toString(),
        isEmbed: true,
      ),
    ];
  }
}

/// Vixsrc provides movie and individual TV-episode embed pages by TMDB/IMDb id.
/// The app currently has TMDB ids, so IMDb-only records are not fabricated.
class VixsrcSourceProvider extends SourceProvider {
  const VixsrcSourceProvider();

  @override
  String get id => 'vixsrc';

  @override
  String get name => 'Vixsrc';

  @override
  int get priority => 40;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb &&
      (media.type == MediaType.movie || media.type == MediaType.series);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    late final String path;
    late final String label;

    if (media.type == MediaType.movie) {
      path = '/movie/${media.sourceId}/';
      label = 'Movie';
    } else {
      final int season = media.seasonNumber ?? 1;
      final int episode = media.episodeNumber ?? 1;
      path = '/tv/${media.sourceId}/$season/$episode/';
      label = 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
    }

    return <SourceStream>[
      SourceStream(
        label: '$label • Vixsrc',
        url: Uri.https('vixsrc.to', path).toString(),
        isEmbed: true,
      ),
    ];
  }
}


/// VidFast embed pages recovered from the reference app's stream failover list.
/// These are provider-owned pages; the app opens them in its embed player and does not
/// scrape manifests or proxy their traffic.
class VidFastSourceProvider extends SourceProvider {
  const VidFastSourceProvider();

  @override
  String get id => 'vidfast';

  @override
  String get name => 'VidFast';

  @override
  int get priority => 10;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb &&
      (media.type == MediaType.movie || media.type == MediaType.series);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final int season = media.seasonNumber ?? 1;
    final int episode = media.episodeNumber ?? 1;
    final String path = media.type == MediaType.movie
        ? '/movie/${media.sourceId}'
        : '/tv/${media.sourceId}/$season/$episode';
    final Uri uri = Uri.https('vidfast.pro', path, <String, String>{'autoPlay': 'true'});
    return <SourceStream>[
      SourceStream(
        label: '${media.type == MediaType.movie ? 'Movie' : 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'} • VidFast',
        url: uri.toString(),
        isEmbed: true,
      ),
    ];
  }
}

/// VidLink embed pages recovered from the reference app's Movie.streamUrl builder.
class VidLinkSourceProvider extends SourceProvider {
  const VidLinkSourceProvider();

  @override
  String get id => 'vidlink';

  @override
  String get name => 'VidLink';

  @override
  int get priority => 12;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb &&
      (media.type == MediaType.movie || media.type == MediaType.series);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final int season = media.seasonNumber ?? 1;
    final int episode = media.episodeNumber ?? 1;
    final String path = media.type == MediaType.movie
        ? '/movie/${media.sourceId}'
        : '/tv/${media.sourceId}/$season/$episode';
    final Uri uri = Uri.https('vidlink.pro', path, <String, String>{'autoplay': 'true'});
    return <SourceStream>[
      SourceStream(
        label: '${media.type == MediaType.movie ? 'Movie' : 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'} • VidLink',
        url: uri.toString(),
        isEmbed: true,
      ),
    ];
  }
}

/// VidSrc embed URLs recovered from StreamAutoResolver in the reference APK.
class VidSrcSourceProvider extends SourceProvider {
  const VidSrcSourceProvider();

  @override
  String get id => 'vidsrc';

  @override
  String get name => 'VidSrc';

  @override
  int get priority => 14;

  @override
  bool get instant => true;

  @override
  bool supports(MediaModel media) =>
      media.source == MetadataSource.tmdb &&
      (media.type == MediaType.movie || media.type == MediaType.series);

  @override
  Future<List<SourceStream>> resolve(MediaModel media) async {
    final int season = media.seasonNumber ?? 1;
    final int episode = media.episodeNumber ?? 1;
    final Uri uri = media.type == MediaType.movie
        ? Uri.https('vidsrc.sh', '/embed/movie', <String, String>{
            'tmdb': '${media.sourceId}',
          })
        : Uri.https('vidsrc.sh', '/embed/tv', <String, String>{
            'tmdb': '${media.sourceId}',
            'season': '$season',
            'episode': '$episode',
          });
    return <SourceStream>[
      SourceStream(
        label: '${media.type == MediaType.movie ? 'Movie' : 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}'} • VidSrc',
        url: uri.toString(),
        isEmbed: true,
      ),
    ];
  }
}
