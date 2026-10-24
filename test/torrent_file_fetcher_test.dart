import 'dart:convert';
import 'dart:io';

import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/features/torrent/data/torrent_file_fetcher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final Uri uri = Uri.parse('https://example.com/demo.torrent');

  test('saves a bencoded file and returns its path', () async {
    final List<int> body = utf8.encode('d8:announce3:urle');
    final MockClient client = MockClient((http.Request request) async {
      return http.Response.bytes(body, 200);
    });

    final String path = await downloadTorrentFile(client, uri);

    addTearDown(() => File(path).parent.deleteSync(recursive: true));
    expect(path, endsWith('.torrent'));
    expect(File(path).readAsBytesSync(), body);
  });

  test('rejects a page that is not a torrent file', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('<html>Not a torrent</html>', 200);
    });

    await expectLater(downloadTorrentFile(client, uri), throwsA(isA<ApiException>()));
  });

  test('reports an HTTP error status', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('nope', 404);
    });

    await expectLater(
      downloadTorrentFile(client, uri),
      throwsA(
        isA<ApiException>().having((ApiException e) => e.message, 'message', contains('404')),
      ),
    );
  });

  test('reports a network failure', () async {
    final MockClient client = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });

    await expectLater(downloadTorrentFile(client, uri), throwsA(isA<ApiException>()));
  });
}
