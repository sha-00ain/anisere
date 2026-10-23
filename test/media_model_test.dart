import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a TMDB movie', () {
    final MediaModel media = MediaModel.fromTmdb(
      <String, dynamic>{
        'id': 603,
        'title': 'The Matrix',
        'overview': 'A hacker learns the truth.',
        'poster_path': '/poster.jpg',
        'backdrop_path': '/backdrop.jpg',
        'vote_average': 8.2,
        'release_date': '1999-03-30',
        'genres': <dynamic>[
          <String, dynamic>{'id': 28, 'name': 'Action'},
        ],
      },
      MediaType.movie,
    );

    expect(media.title, 'The Matrix');
    expect(media.year, 1999);
    expect(media.rating, closeTo(8.2, 0.001));
    expect(media.genres, <String>['Action']);
    expect(media.posterUrl, endsWith('/poster.jpg'));
    expect(media.backdropUrl, endsWith('/backdrop.jpg'));
    expect(media.uid, 'tmdb:movie:603');
  });

  test('parses a TMDB series and tolerates missing fields', () {
    final MediaModel media = MediaModel.fromTmdb(
      <String, dynamic>{
        'id': 1396,
        'name': 'Breaking Bad',
        'first_air_date': '2008-01-20',
      },
      MediaType.series,
    );

    expect(media.title, 'Breaking Bad');
    expect(media.year, 2008);
    expect(media.overview, '');
    expect(media.posterUrl, isNull);
    expect(media.rating, 0);
    expect(media.type, MediaType.series);
  });

  test('parses an AniList anime', () {
    final MediaModel media = MediaModel.fromAniList(
      <String, dynamic>{
        'id': 16498,
        'title': <String, dynamic>{
          'romaji': 'Shingeki no Kyojin',
          'english': null,
          'native': 'native title',
        },
        'description': 'Line one<br>Line two <i>italic</i>',
        'coverImage': <String, dynamic>{'large': 'https://img/large.jpg'},
        'bannerImage': 'https://img/banner.jpg',
        'averageScore': 85,
        'genres': <dynamic>['Action', 'Drama'],
        'episodes': 25,
        'status': 'FINISHED',
        'seasonYear': 2013,
      },
    );

    expect(media.title, 'Shingeki no Kyojin');
    expect(media.rating, closeTo(8.5, 0.001));
    expect(media.overview, 'Line one\nLine two italic');
    expect(media.posterUrl, 'https://img/large.jpg');
    expect(media.backdropUrl, 'https://img/banner.jpg');
    expect(media.genres, <String>['Action', 'Drama']);
    expect(media.episodeCount, 25);
    expect(media.status, 'Finished');
    expect(media.year, 2013);
    expect(media.type, MediaType.anime);
    expect(media.ref, (source: MetadataSource.anilist, type: MediaType.anime, id: 16498));
  });

  test('keeps other names of a title for BDIX searches', () {
    final MediaModel movie = MediaModel.fromTmdb(
      <String, dynamic>{
        'id': 129,
        'title': 'Spirited Away',
        'original_title': 'Sen to Chihiro',
      },
      MediaType.movie,
    );
    final MediaModel anime = MediaModel.fromAniList(
      <String, dynamic>{
        'id': 1,
        'title': <String, dynamic>{
          'romaji': 'Shingeki no Kyojin',
          'english': 'Attack on Titan',
          'native': 'native title',
        },
      },
    );

    expect(movie.altTitles, <String>['Sen to Chihiro']);
    expect(anime.title, 'Attack on Titan');
    expect(anime.altTitles, <String>['Shingeki no Kyojin', 'native title']);
  });
}
