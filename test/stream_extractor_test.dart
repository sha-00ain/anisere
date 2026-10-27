import 'package:anisere/features/sources/data/stream_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Uri base = Uri.parse('http://10.0.0.5/page/watch.html');

  test('finds tags, quoted links and escaped script addresses, best format first', () {
    const String html = '''
<html><body>
<video controls poster="poster.jpg"><source src="/files/movie.mp4" type="video/mp4"></video>
<a href="trailer.mkv">Trailer</a>
<script>var player = {"file":"http:\\/\\/10.0.0.5\\/hls\\/index.m3u8", poster: 'cover.png'};</script>
</body></html>
''';

    final List<Uri> urls = extractStreamUrls(html, base);

    expect(urls.map((Uri u) => u.toString()), <String>[
      'http://10.0.0.5/hls/index.m3u8',
      'http://10.0.0.5/files/movie.mp4',
      'http://10.0.0.5/page/trailer.mkv',
    ]);
  });

  test('decodes &amp; and keeps tag sources that have no file extension, last', () {
    const String html = '''
<video src="/stream?id=7&amp;t=1"></video>
<a href="clip.mp4?token=a&amp;x=1">clip</a>
''';

    final List<Uri> urls = extractStreamUrls(html, base);

    expect(urls.map((Uri u) => u.toString()), <String>[
      'http://10.0.0.5/page/clip.mp4?token=a&x=1',
      'http://10.0.0.5/stream?id=7&t=1',
    ]);
  });

  test('removes duplicates and ignores other schemes', () {
    const String html = '''
<source src="data:video/mp4;base64,AAAA">
<a href="ftp://10.0.0.5/a.mp4">ftp</a>
<a href="one.mp4">1</a>
<a href="one.mp4">again</a>
''';

    final List<Uri> urls = extractStreamUrls(html, base);

    expect(urls.map((Uri u) => u.toString()), <String>['http://10.0.0.5/page/one.mp4']);
  });

  test('a page without video links gives an empty list', () {
    expect(extractStreamUrls('<html><img src="poster.jpg"></html>', base), isEmpty);
  });

  test('looksLikeMediaUrl checks the file extension of the path', () {
    expect(looksLikeMediaUrl(Uri.parse('http://a/b/Movie.MKV?x=1')), isTrue);
    expect(looksLikeMediaUrl(Uri.parse('http://a/stream.m3u8')), isTrue);
    expect(looksLikeMediaUrl(Uri.parse('http://a/b/page.html')), isFalse);
    expect(looksLikeMediaUrl(Uri.parse('http://a/b')), isFalse);
  });
}
