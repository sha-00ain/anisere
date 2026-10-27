import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/browser_headers.dart';
import 'package:anisere/features/sources/data/page_resolver.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final Uri page = Uri.parse('http://10.0.0.5/watch/matrix.html');

  test('an address that already is a video file is returned without any request', () async {
    final MockClient client = MockClient((http.Request request) async {
      fail('No request expected for a direct video address.');
    });

    final List<SourceStream> streams =
        await PageResolver(client: client).resolve(Uri.parse('http://10.0.0.5/a/movie.mp4'));

    expect(streams.single.url, 'http://10.0.0.5/a/movie.mp4');
    expect(streams.single.label, 'movie.mp4');
    expect(streams.single.headers['Referer'], 'http://10.0.0.5/');
    expect(streams.single.headers['User-Agent'], browserUserAgent);
  });

  test('a page is searched for video links and the streams carry the page headers', () async {
    late http.Request sent;
    final MockClient client = MockClient((http.Request request) async {
      sent = request;
      return http.Response(
        '<video><source src="/files/movie.mp4"></video><a href="/hls/index.m3u8">hls</a>',
        200,
      );
    });

    final List<SourceStream> streams = await PageResolver(client: client).resolve(page);

    expect(streams.map((SourceStream s) => s.url), <String>[
      'http://10.0.0.5/hls/index.m3u8',
      'http://10.0.0.5/files/movie.mp4',
    ]);
    expect(sent.headers['User-Agent'], browserUserAgent);
    expect(sent.headers['Referer'], 'http://10.0.0.5/');
    expect(streams.first.headers['Referer'], 'http://10.0.0.5/');
  });

  test('extra headers win over the browser-like ones', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('<a href="a.mp4">a</a>', 200);
    });

    final List<SourceStream> streams = await PageResolver(client: client).resolve(
      page,
      headers: <String, String>{'Referer': 'http://custom.example/'},
    );

    expect(streams.single.headers['Referer'], 'http://custom.example/');
    expect(streams.single.headers['User-Agent'], browserUserAgent);
  });

  test('a page without a video link is reported', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('<html>nothing here</html>', 200);
    });

    await expectLater(
      PageResolver(client: client).resolve(page),
      throwsA(
        isA<ApiException>().having(
          (ApiException e) => e.message,
          'message',
          'No video link found on that page.',
        ),
      ),
    );
  });

  test('a page that cannot be opened is reported', () async {
    final MockClient notFound = MockClient((http.Request request) async {
      return http.Response('nope', 404);
    });
    final MockClient broken = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });

    for (final MockClient client in <MockClient>[notFound, broken]) {
      await expectLater(
        PageResolver(client: client).resolve(page),
        throwsA(
          isA<ApiException>().having(
            (ApiException e) => e.message,
            'message',
            'The page could not be opened.',
          ),
        ),
      );
    }
  });

  test('only http and https links are accepted', () async {
    final MockClient client = MockClient((http.Request request) async => http.Response('', 200));

    await expectLater(
      PageResolver(client: client).resolve(Uri.parse('ftp://10.0.0.5/a')),
      throwsA(isA<ApiException>()),
    );
  });
}
