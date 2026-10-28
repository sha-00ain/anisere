import 'dart:convert';

import 'package:anisere/features/bdix/data/media_server_searcher.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_jellyfin.dart';

void main() {
  const BdixServer guestServer = BdixServer(
    name: 'Media',
    baseUrl: 'http://10.0.0.7:8096/',
    kind: BdixKind.mediaServer,
  );

  test('logs in as the guest user, finds the movie and returns a stream address', () async {
    final List<http.Request> log = <http.Request>[];
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin(log: log));

    final List<BdixMatch> matches = await searcher.search(
      guestServer,
      titles: <String>['The Matrix'],
      year: 1999,
      latencyMs: 12,
    );

    expect(matches.length, 1);
    expect(matches.single.label, 'The Matrix (1999)');
    expect(
      matches.single.url,
      'http://10.0.0.7:8096/Videos/m1/stream?static=true&api_key=tok&MediaSourceId=m1',
    );
    expect(matches.single.score, closeTo(1.0, 0.001));
    expect(matches.single.latencyMs, 12);
    expect(matches.single.fileName, 'The Matrix (1999)');

    final http.Request login = log.firstWhere((http.Request r) => r.method == 'POST');
    expect(jsonDecode(login.body), <String, dynamic>{'Username': 'guest', 'Pw': ''});
    final http.Request items = log.firstWhere((http.Request r) => r.url.path == '/Users/u1/Items');
    expect(items.headers['X-Emby-Token'], 'tok');
    expect(items.url.queryParameters['SearchTerm'], 'The Matrix');
  });

  test('returns every episode of a matching series', () async {
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin());

    final List<BdixMatch> matches =
        await searcher.search(guestServer, titles: <String>['Breaking Bad']);

    expect(matches.map((BdixMatch m) => m.label), <String>[
      'Breaking Bad/S01E01 Pilot',
      'Breaking Bad/S01E02 Cat in the Bag',
    ]);
    expect(matches.first.url, contains('/Videos/e1/stream'));
    expect(matches.last.url, contains('/Videos/e2/stream'));
  });

  test('uses the user name and password of the server and skips the public user list', () async {
    final List<http.Request> log = <http.Request>[];
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin(log: log));
    const BdixServer withLogin = BdixServer(
      name: 'Media',
      baseUrl: 'http://10.0.0.7:8096/',
      kind: BdixKind.mediaServer,
      username: 'alice',
      password: 'secret',
    );

    final List<BdixMatch> matches =
        await searcher.search(withLogin, titles: <String>['The Matrix'], year: 1999);

    expect(matches.length, 1);
    expect(log.any((http.Request r) => r.url.path == '/Users/Public'), isFalse);
    final http.Request login = log.firstWhere((http.Request r) => r.method == 'POST');
    expect(jsonDecode(login.body), <String, dynamic>{'Username': 'alice', 'Pw': 'secret'});
  });

  test('a wrong password gives no results', () async {
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin());
    const BdixServer wrong = BdixServer(
      name: 'Media',
      baseUrl: 'http://10.0.0.7:8096/',
      kind: BdixKind.mediaServer,
      username: 'alice',
      password: 'nope',
    );

    expect(await searcher.search(wrong, titles: <String>['The Matrix']), isEmpty);
  });

  test('a server without a guest user gives no results and does not search', () async {
    final List<http.Request> log = <http.Request>[];
    final MediaServerSearcher searcher =
        MediaServerSearcher(client: fakeJellyfin(log: log, guestAllowed: false));

    expect(await searcher.search(guestServer, titles: <String>['The Matrix']), isEmpty);
    expect(log.any((http.Request r) => r.url.path.endsWith('/Items')), isFalse);
  });

  test('the login is kept for later searches until sessions are cleared', () async {
    final List<http.Request> log = <http.Request>[];
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin(log: log));
    int logins() => log.where((http.Request r) => r.method == 'POST').length;

    await searcher.search(guestServer, titles: <String>['The Matrix'], year: 1999);
    await searcher.search(guestServer, titles: <String>['Breaking Bad']);
    expect(logins(), 1);

    searcher.clearSessions();
    await searcher.search(guestServer, titles: <String>['The Matrix'], year: 1999);
    expect(logins(), 2);
  });

  test('a movie from another year does not match', () async {
    final MediaServerSearcher searcher = MediaServerSearcher(client: fakeJellyfin());

    // "The Matrix" 1999 is in the library, a 2010 film with this name is not.
    expect(
      await searcher.search(guestServer, titles: <String>['The Matrix'], year: 2010),
      isEmpty,
    );
  });

  test('server errors give no results instead of an exception', () async {
    final MockClient broken = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });
    final MediaServerSearcher searcher = MediaServerSearcher(client: broken);

    expect(await searcher.search(guestServer, titles: <String>['The Matrix']), isEmpty);
  });
}
