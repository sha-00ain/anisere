import 'package:anisere/features/bdix/data/title_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizeTitle drops extensions, tags and punctuation', () {
    expect(
      normalizeTitle('The.Matrix.1999.1080p.BluRay.x264.mkv'),
      'the matrix 1999 1080p bluray x264',
    );
    expect(normalizeTitle('Spider-Man: No Way Home (2021)'), 'spider man no way home');
  });

  test('an exact folder name with the right year scores 1', () {
    expect(matchScore('The Matrix (1999)', 'The Matrix', year: 1999), closeTo(1.0, 0.001));
    expect(matchScore('The Matrix', 'The Matrix', year: 1999), closeTo(1.0, 0.001));
  });

  test('release tags such as resolution and source do not lower the score', () {
    expect(matchScore('Attack on Titan [1080p]', 'Attack on Titan'), closeTo(1.0, 0.001));
  });

  test('an extra word lowers the score a little', () {
    expect(matchScore('Naruto Shippuden', 'Naruto'), closeTo(0.88, 0.001));
    expect(matchScore('Attack.on.Titan.S01E01.1080p.WEB-DL', 'Attack on Titan'), closeTo(0.88, 0.001));
  });

  test('a sequel from another year falls below the match threshold', () {
    final double score =
        matchScore('The.Matrix.Reloaded.2003.1080p.BluRay.x264', 'The Matrix', year: 1999);

    expect(score, closeTo(0.58, 0.001));
    expect(score, lessThan(0.75));
  });

  test('a year that is part of the title is not treated as a release year', () {
    expect(matchScore('Blade Runner 2049', 'Blade Runner 2049', year: 2017), closeTo(1.0, 0.001));
    expect(matchScore('Blade Runner 2049 (2017)', 'Blade Runner 2049', year: 2017), closeTo(1.0, 0.001));
  });

  test('missing words and unrelated names score low', () {
    expect(matchScore('Attack', 'Attack on Titan'), lessThan(0.5));
    expect(matchScore('Frozen', 'The Matrix'), 0);
    expect(matchScore('Anything', ''), 0);
  });

  test('non-latin titles are compared too', () {
    expect(matchScore('進撃の巨人', '進撃の巨人'), closeTo(1.0, 0.001));
  });

  test('bucketMatches picks year, decade and letter folders that can hold the title', () {
    expect(bucketMatches('1999', 'The Matrix', year: 1999), isTrue);
    expect(bucketMatches('2000', 'The Matrix', year: 1999), isFalse);
    expect(bucketMatches('1999', 'The Matrix'), isFalse);
    expect(bucketMatches('1990s', 'The Matrix', year: 1999), isTrue);
    expect(bucketMatches('2010s', 'The Matrix', year: 1999), isFalse);
    expect(bucketMatches('1990-1999', 'The Matrix', year: 1995), isTrue);
    expect(bucketMatches('2000-2009', 'The Matrix', year: 1995), isFalse);
    // "The Matrix" can be filed under T or under M.
    expect(bucketMatches('T', 'The Matrix'), isTrue);
    expect(bucketMatches('m', 'The Matrix'), isTrue);
    expect(bucketMatches('A', 'The Matrix'), isFalse);
    expect(bucketMatches('A-C', 'Batman'), isTrue);
    expect(bucketMatches('D-F', 'Batman'), isFalse);
    expect(bucketMatches('0-9', '2012'), isTrue);
    expect(bucketMatches('0-9', 'Matrix'), isFalse);
    expect(bucketMatches('Hindi', 'The Matrix', year: 1999), isFalse);
  });

  test('matches numeric category ranges such as 0-10', () {
    expect(bucketMatches('0-10', '7 Samurai'), isTrue);
    expect(bucketMatches('0-10', 'The Matrix'), isFalse);
  });
}
