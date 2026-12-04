import 'dart:convert';

import 'package:anisere/features/bdix/data/server_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_jellyfin.dart';

MockClient _site({required String rootHtml, Object? publicInfo}) {
  return MockClient((http.Request request) async {
    if (request.url.path.endsWith('/System/Info/Public')) {
      if (publicInfo == null) {
        return http.Response('not found', 404);
      }
      return http.Response.bytes(utf8.encode(jsonEncode(publicInfo)), 200);
    }
    return http.Response(rootHtml, 200);
  });
}

void main() {
  final Uri base = Uri.parse('http://10.0.0.7:8096/');

  test('detectMediaServer tells Jellyfin from Emby', () async {
    final MediaServerInfo? jellyfin = await detectMediaServer(fakeJellyfin(), base);
    final MediaServerInfo? emby = await detectMediaServer(
      _site(
        rootHtml: '',
        publicInfo: <String, dynamic>{'ServerName': 'E', 'Version': '4.8.0', 'Id': 'x'},
      ),
      base,
    );

    expect(jellyfin?.product, 'Jellyfin');
    expect(jellyfin?.name, 'Home');
    expect(jellyfin?.version, '10.9.0');
    expect(emby?.product, 'Emby');
    expect(emby?.name, 'E');
  });

  test('detectMediaServer says no for other pages and never throws', () async {
    expect(await detectMediaServer(_site(rootHtml: '<html>hi</html>'), base), isNull);
    expect(
      await detectMediaServer(
        _site(rootHtml: '', publicInfo: <String, dynamic>{'ServerName': 'x'}),
        base,
      ),
      isNull,
    );
    final MockClient broken = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });
    expect(await detectMediaServer(broken, base), isNull);
  });

  test('detectMediaServer asks below the path of the address', () async {
    late Uri asked;
    final MockClient client = MockClient((http.Request request) async {
      asked = request.url;
      return http.Response('not found', 404);
    });

    await detectMediaServer(client, Uri.parse('http://10.0.0.7/jellyfin/'));

    expect(asked.path, '/jellyfin/System/Info/Public');
  });

  test('inspectServer recognises a directory listing', () async {
    final ServerReport report = await inspectServer(
      _site(rootHtml: '<html><head><title>Index of /</title></head></html>'),
      Uri.parse('http://10.0.0.5/'),
    );

    expect(report.kind, 'directory listing');
    expect(report.text, contains('Type: directory listing'));
  });

  test('inspectServer recognises a Jellyfin server', () async {
    final ServerReport report = await inspectServer(fakeJellyfin(), base);

    expect(report.kind, 'Jellyfin');
    expect(report.lines, contains('Type: Jellyfin server'));
    expect(report.lines, contains('Server name: Home'));
    expect(report.lines, contains('Version: 10.9.0'));
  });

  test('inspectServer describes a custom website', () async {
    const String html = '<html><head><title> My  Movies </title><script src="a.js"></script>'
        '<script>1</script></head><body><input type="search" name="q">'
        '<a href="/a">a</a> <a href="/b">b</a> <a href="/c">c</a></body></html>';

    final ServerReport report =
        await inspectServer(_site(rootHtml: html), Uri.parse('http://10.0.0.9/'));

    expect(report.kind, 'web page');
    expect(report.lines, contains('Page title: My Movies'));
    expect(report.lines, contains('Links on the page: 3'));
    expect(report.lines, contains('Search box in the page: yes'));
    expect(report.lines, contains('Scripts on the page: 2'));
    expect(report.text, contains('The BDIX crawler can follow same-site category/watch links'));
  });

  test('inspectServer says when there is no search box', () async {
    final ServerReport report = await inspectServer(
      _site(rootHtml: '<html><body><a href="/a">a</a></body></html>'),
      Uri.parse('http://10.0.0.9/'),
    );

    expect(report.lines, contains('Search box in the page: no'));
    expect(report.lines, contains('Page title: (none)'));
  });

  test('inspectServer reports an address that does not answer', () async {
    final MockClient broken = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });

    final ServerReport report = await inspectServer(broken, Uri.parse('http://10.0.0.9/'));

    expect(report.kind, 'not reachable');
    expect(report.text, contains('Type: not reachable'));
  });
}
