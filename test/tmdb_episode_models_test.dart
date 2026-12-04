import 'package:anisere/features/media/data/tmdb_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses TMDB season metadata', () {
    final TmdbSeason season = TmdbSeason.fromJson(<String, dynamic>{
      'id': 10,
      'name': 'Season 1',
      'season_number': 1,
      'episode_count': 12,
    });
    expect(season.seasonNumber, 1);
    expect(season.episodeCount, 12);
  });

  test('parses TMDB episode metadata and still image', () {
    final TmdbEpisode episode = TmdbEpisode.fromJson(<String, dynamic>{
      'id': 20,
      'name': 'Pilot',
      'episode_number': 1,
      'overview': 'First episode',
      'still_path': '/episode.jpg',
    });
    expect(episode.name, 'Pilot');
    expect(episode.episodeNumber, 1);
    expect(episode.stillUrl, 'https://image.tmdb.org/t/p/w300/episode.jpg');
  });
}
