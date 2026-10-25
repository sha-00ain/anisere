import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/network/http_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final Uri uri = Uri.parse('https://example.com/data');

  test('getJsonList returns a top-level array and getJson refuses it', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('[1, 2, 3]', 200);
    });

    expect(await getJsonList(client, uri), <dynamic>[1, 2, 3]);
    await expectLater(getJson(client, uri), throwsA(isA<ApiException>()));
  });

  test('getJsonList refuses an object', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('{"a": 1}', 200);
    });

    await expectLater(getJsonList(client, uri), throwsA(isA<ApiException>()));
  });

  test('extra headers are sent and override the default Accept', () async {
    late http.Request sent;
    final MockClient client = MockClient((http.Request request) async {
      sent = request;
      return http.Response('{}', 200);
    });

    await getJson(client, uri, headers: <String, String>{'Accept': 'application/vnd.api+json', 'X-Test': '1'});

    expect(sent.headers['Accept'], 'application/vnd.api+json');
    expect(sent.headers['X-Test'], '1');
  });
}
