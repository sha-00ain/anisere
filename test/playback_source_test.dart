import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tryParse accepts an https link and keeps the optional headers', () {
    final PlaybackSource? source = PlaybackSource.tryParse(
      url: '  https://example.com/video/master.m3u8 ',
      title: 'Demo',
      referer: 'https://example.com/',
      userAgent: 'AniSere/1.0',
    );

    expect(source, isNotNull);
    expect(source!.url, 'https://example.com/video/master.m3u8');
    expect(source.title, 'Demo');
    expect(source.headers['Referer'], 'https://example.com/');
    expect(source.headers['User-Agent'], 'AniSere/1.0');
  });

  test('tryParse leaves out empty headers', () {
    final PlaybackSource? source =
        PlaybackSource.tryParse(url: 'http://192.168.0.5/movie.mp4', title: 'Local');

    expect(source, isNotNull);
    expect(source!.headers, isEmpty);
  });

  test('tryParse accepts direct FTP media URLs', () {
    final PlaybackSource? source = PlaybackSource.tryParse(
      url: 'ftp://media.example.com/Movies/demo.mp4',
      title: 'FTP demo',
    );
    expect(source, isNotNull);
    expect(source!.url, 'ftp://media.example.com/Movies/demo.mp4');
    expect(source.headers, isEmpty);
  });

  test('tryParse rejects anything that is not a supported media link', () {
    expect(PlaybackSource.tryParse(url: '', title: 't'), isNull);
    expect(PlaybackSource.tryParse(url: 'not a link', title: 't'), isNull);
    expect(PlaybackSource.tryParse(url: 'file:///tmp/a.mp4', title: 't'), isNull);
    expect(PlaybackSource.tryParse(url: 'https://', title: 't'), isNull);
  });

  test('sample streams are valid http(s) links', () {
    for (final PlaybackSource sample in sampleStreams) {
      expect(PlaybackSource.tryParse(url: sample.url, title: sample.title), isNotNull);
    }
  });
}
