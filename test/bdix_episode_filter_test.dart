import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/bdix_source.dart';
import 'package:anisere/features/sources/domain/title_utils.dart';
import 'package:flutter_test/flutter_test.dart';

BdixMatch _match(String file) {
  return BdixMatch(
    server: const BdixServer(name: 'S', baseUrl: 'http://10.0.0.1/'),
    label: 'Show/$file',
    url: 'http://10.0.0.1/Show/$file',
    score: 1,
  );
}

const MediaModel _series = MediaModel(
  source: MetadataSource.tmdb,
  type: MediaType.series,
  sourceId: 1,
  title: 'Show S01E02',
  seasonNumber: 1,
  episodeNumber: 2,
);

void main() {
  test('only the files of the wanted episode are offered first', () {
    final List<BdixMatch> matches = <BdixMatch>[
      _match('Show.S01E01.1080p.mkv'),
      _match('Show.S01E02.1080p.mkv'),
      _match('Show.S02E02.1080p.mkv'),
      _match('Show.S01E02.720p.mkv'),
    ];

    final List<BdixMatch> chosen = BdixSourceProvider.forEpisode(matches, _series);

    expect(chosen.map((BdixMatch m) => m.fileName), <String>[
      'Show.S01E02.1080p.mkv',
      'Show.S01E02.720p.mkv',
    ]);
  });

  test('when no file names the episode, every file is kept', () {
    final List<BdixMatch> matches = <BdixMatch>[_match('Part A.mkv'), _match('Part B.mkv')];

    expect(BdixSourceProvider.forEpisode(matches, _series), hasLength(2));
  });

  test('a movie keeps every file', () {
    final List<BdixMatch> matches = <BdixMatch>[_match('Movie.2020.mkv'), _match('Movie.2020.720p.mkv')];
    const MediaModel movie =
        MediaModel(source: MetadataSource.tmdb, type: MediaType.movie, sourceId: 2, title: 'Movie');

    expect(BdixSourceProvider.forEpisode(matches, movie), hasLength(2));
  });

  test('searchTitles adds the title without season words and without the subtitle', () {
    final List<String> titles = searchTitles(
      'Chitose Is in the Ramune Bottle Season 2 Episode 3',
      <String>['Chitose-kun wa Ramune Bin no Naka'],
    );

    expect(titles.first, 'Chitose Is in the Ramune Bottle Season 2');
    expect(titles, contains('Chitose Is in the Ramune Bottle'));
    expect(titles, contains('Chitose-kun wa Ramune Bin no Naka'));
  });

  test('searchTitles drops the part after a colon', () {
    final List<String> titles = searchTitles('Fate/stay night: Heaven\'s Feel', const <String>[]);

    expect(titles, contains('Fate/stay night'));
  });
}
