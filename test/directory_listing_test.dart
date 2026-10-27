import 'package:anisere/features/bdix/data/directory_listing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses an Apache style listing and skips sort, parent and external links', () {
    const String html = '''
<html><head><title>Index of /Movies</title></head><body><h1>Index of /Movies</h1>
<table>
<tr><th><a href="?C=N;O=D">Name</a></th></tr>
<tr><td><a href="/">Parent Directory</a></td></tr>
<tr><td><a href="../">../</a></td></tr>
<tr><td><a href="The%20Matrix%20(1999)/">The Matrix (1999)/</a></td></tr>
<tr><td><a href="Movie.2020.mkv">Movie.2020.mkv</a></td></tr>
<tr><td><a href="http://other.example.com/x/">external</a></td></tr>
<tr><td><a href="Movie.2020.mkv">duplicate</a></td></tr>
</table></body></html>
''';

    final List<ListingEntry> entries =
        parseDirectoryListing(html, Uri.parse('http://10.0.0.5/Movies/'));

    expect(entries.length, 2);
    expect(entries[0].name, 'The Matrix (1999)');
    expect(entries[0].isDirectory, isTrue);
    expect(entries[0].uri.toString(), endsWith('/Movies/The%20Matrix%20(1999)/'));
    expect(entries[1].name, 'Movie.2020.mkv');
    expect(entries[1].isDirectory, isFalse);
    expect(entries[1].uri.toString(), 'http://10.0.0.5/Movies/Movie.2020.mkv');
  });

  test('parses absolute paths and single quoted links', () {
    const String html = '''
<html><head><title>Index of /Series/Show/</title></head><body>
<a href='/Series/Show/Season%201/'>Season 1/</a>
<a href="/Series/Show/ep01.mkv">ep01.mkv</a>
<a href="/Series/">Series</a>
<a href="mailto:admin@example.com">mail</a>
</body></html>
''';

    final List<ListingEntry> entries =
        parseDirectoryListing(html, Uri.parse('http://10.0.0.5/Series/Show/'));

    expect(entries.map((ListingEntry e) => e.name), <String>['Season 1', 'ep01.mkv']);
    expect(entries.first.isDirectory, isTrue);
    expect(entries.last.isDirectory, isFalse);
  });

  test('looksLikeDirectoryListing recognises Index of pages only', () {
    expect(looksLikeDirectoryListing('<html><head><title>Index of /</title></head>'), isTrue);
    expect(looksLikeDirectoryListing('<h1>Index of /Movies</h1>'), isTrue);
    expect(looksLikeDirectoryListing('<html><title>Router login</title></html>'), isFalse);
    expect(looksLikeDirectoryListing('<p>Index of</p>'), isFalse);
  });

  test('isVideoFileName checks the extension', () {
    expect(isVideoFileName('Movie.MKV'), isTrue);
    expect(isVideoFileName('clip.mp4'), isTrue);
    expect(isVideoFileName('stream.m3u8'), isTrue);
    expect(isVideoFileName('subs.srt'), isFalse);
    expect(isVideoFileName('readme'), isFalse);
    expect(isVideoFileName('trailing.'), isFalse);
  });

  test('looksLikeDirectoryListing also recognises Python style listings', () {
    expect(looksLikeDirectoryListing('<h1>Directory listing for /movies/</h1>'), isTrue);
    expect(looksLikeDirectoryListing('<title>Directory Listing</title>'), isTrue);
    expect(looksLikeDirectoryListing('<title>Listing of /</title>'), isTrue);
    expect(looksLikeDirectoryListing('<title>Welcome</title>'), isFalse);
  });
}
