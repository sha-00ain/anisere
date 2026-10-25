import 'package:anisere/features/media/domain/media_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a Jikan anime', () {
    final MediaModel media = MediaModel.fromJikan(<String, dynamic>{
      'mal_id': 16498,
      'title': 'Shingeki no Kyojin',
      'title_english': 'Attack on Titan',
      'title_japanese': 'native title',
      'synopsis': 'Humans fight giants.',
      'images': <String, dynamic>{
        'jpg': <String, dynamic>{
          'image_url': 'https://img/small.jpg',
          'large_image_url': 'https://img/large.jpg',
        },
      },
      'score': 8.54,
      'genres': <dynamic>[
        <String, dynamic>{'mal_id': 1, 'name': 'Action'},
      ],
      'episodes': 25,
      'status': 'Finished Airing',
      'aired': <String, dynamic>{
        'prop': <String, dynamic>{
          'from': <String, dynamic>{'year': 2013},
        },
      },
    });

    expect(media.source, MetadataSource.jikan);
    expect(media.type, MediaType.anime);
    expect(media.sourceId, 16498);
    expect(media.title, 'Attack on Titan');
    expect(media.altTitles, <String>['Shingeki no Kyojin', 'native title']);
    expect(media.posterUrl, 'https://img/large.jpg');
    expect(media.rating, closeTo(8.54, 0.001));
    expect(media.genres, <String>['Action']);
    expect(media.year, 2013);
    expect(media.episodeCount, 25);
    expect(media.uid, 'jikan:anime:16498');
  });

  test('parses a Kitsu anime and tolerates missing fields', () {
    final MediaModel media = MediaModel.fromKitsu(<String, dynamic>{
      'id': '7442',
      'attributes': <String, dynamic>{
        'canonicalTitle': 'Shingeki no Kyojin',
        'titles': <String, dynamic>{'en': 'Attack on Titan', 'ja_jp': 'native title'},
        'synopsis': 'Humans fight giants.',
        'posterImage': <String, dynamic>{'large': 'https://img/poster.jpg'},
        'coverImage': <String, dynamic>{'original': 'https://img/cover.jpg'},
        'averageRating': '82.5',
        'startDate': '2013-04-07',
        'episodeCount': 25,
        'status': 'finished',
      },
    });
    final MediaModel bare = MediaModel.fromKitsu(<String, dynamic>{'id': '1'});

    expect(media.source, MetadataSource.kitsu);
    expect(media.sourceId, 7442);
    expect(media.title, 'Attack on Titan');
    expect(media.altTitles, <String>['Shingeki no Kyojin', 'native title']);
    expect(media.posterUrl, 'https://img/poster.jpg');
    expect(media.backdropUrl, 'https://img/cover.jpg');
    expect(media.rating, closeTo(8.25, 0.001));
    expect(media.year, 2013);
    expect(media.status, 'Finished');
    expect(bare.title, 'Untitled');
    expect(bare.rating, 0);
  });

  test('parses a TVmaze show', () {
    final MediaModel media = MediaModel.fromTvmaze(<String, dynamic>{
      'id': 169,
      'name': 'Breaking Bad',
      'summary': '<p>A teacher <b>cooks</b>.</p>',
      'image': <String, dynamic>{
        'medium': 'https://img/medium.jpg',
        'original': 'https://img/original.jpg',
      },
      'rating': <String, dynamic>{'average': 9.2},
      'genres': <dynamic>['Drama', 'Crime'],
      'premiered': '2008-01-20',
      'status': 'Ended',
    });

    expect(media.source, MetadataSource.tvmaze);
    expect(media.type, MediaType.series);
    expect(media.title, 'Breaking Bad');
    expect(media.overview, 'A teacher cooks.');
    expect(media.posterUrl, 'https://img/medium.jpg');
    expect(media.backdropUrl, 'https://img/original.jpg');
    expect(media.rating, closeTo(9.2, 0.001));
    expect(media.genres, <String>['Drama', 'Crime']);
    expect(media.year, 2008);
  });
}
