import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';

/// [base] pointing at one episode of a TMDB series: the season and episode numbers are what the
/// sources use to open the right episode.
MediaModel tmdbEpisodeMedia(
  MediaModel base, {
  required int season,
  required int episode,
  String? episodeName,
  String? overview,
  String? still,
}) {
  final String code =
      'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
  return base.copyWith(
    title: '${baseTitle(base.title)} $code${episodeName == null ? '' : ' - $episodeName'}',
    overview: overview ?? base.overview,
    backdropUrl: still ?? base.backdropUrl,
    seasonNumber: season,
    episodeNumber: episode,
  );
}

/// [base] pointing at one episode of an anime entry.
MediaModel animeEpisodeMedia(MediaModel base, int episode) {
  return base.copyWith(
    title: '${baseTitle(base.title)} Episode $episode',
    episodeNumber: episode,
  );
}
