import 'package:anisere/core/network/http_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final Uri uri = Uri.parse('http://10.0.0.1/');

  test('fetchTextPrefix returns at most maxBytes of a long page', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('a' * 20000, 200);
    });

    final String? text = await fetchTextPrefix(client, uri, maxBytes: 8192);

    expect(text, isNotNull);
    expect(text!.length, 8192);
  });

  test('fetchTextPrefix returns a short page completely', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('<title>Index of /</title>', 200);
    });

    expect(await fetchTextPrefix(client, uri), '<title>Index of /</title>');
  });

  test('fetchTextPrefix returns null for error statuses', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('nope', 404);
    });

    expect(await fetchTextPrefix(client, uri), isNull);
  });

  test('fetchTextPrefix sends the given headers', () async {
    late http.Request sent;
    final MockClient client = MockClient((http.Request request) async {
      sent = request;
      return http.Response('ok', 200);
    });

    await fetchTextPrefix(
      client,
      uri,
      headers: <String, String>{'Referer': 'http://10.0.0.1/', 'User-Agent': 'Test'},
    );

    expect(sent.headers['Referer'], 'http://10.0.0.1/');
    expect(sent.headers['User-Agent'], 'Test');
  });
}
