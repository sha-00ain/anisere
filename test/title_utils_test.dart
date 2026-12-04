import 'package:anisere/features/sources/domain/title_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('baseTitle removes the episode text the app adds', () {
    expect(baseTitle('One Piece Episode 3'), 'One Piece');
    expect(baseTitle('Show - Episode 12'), 'Show');
    expect(baseTitle('Episode Zero'), 'Episode Zero');
    expect(baseTitle('Plain Title'), 'Plain Title');
  });

  test('detectAudio reads the audio from a file name', () {
    expect(detectAudio('Movie.2020.1080p.Dual.Audio.Hindi-English.mkv'), 'dual');
    expect(detectAudio('Movie 2020 Hindi 720p.mkv'), 'hindi');
    expect(detectAudio('Show S01E01 Bangla Dubbed.mp4'), 'bangla');
    expect(detectAudio('Movie.2020.English.mkv'), 'english');
    expect(detectAudio('Movie.2020.1080p.mkv'), isNull);
  });
}
