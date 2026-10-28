import 'package:anisere/core/network/http_helpers.dart';
import 'package:anisere/features/bdix/data/title_matcher.dart';
import 'package:anisere/features/bdix/domain/bdix_route.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:http/http.dart' as http;

class _Session {
  const _Session(this.token, this.userId, this.created);

  final String token;
  final String userId;
  final DateTime created;
}

class _Item {
  const _Item({required this.id, required this.name, required this.type, this.year});

  final String id;
  final String name;
  final String type;
  final int? year;
}

class _Hit {
  const _Hit(this.item, this.score);

  final _Item item;
  final double score;
}

/// Searches a Jellyfin or Emby server through its official API and returns playable addresses.
///
/// Login: with a user name and password set on the server it logs in with them. Otherwise it
/// tries the public users of the server (a guest account without a password). A server that
/// needs a login you do not have gives no results.
class MediaServerSearcher {
  MediaServerSearcher({
    required this.client,
    this.sessionTtl = const Duration(minutes: 30),
    this.timeout = const Duration(seconds: 6),
    this.threshold = 0.75,
  });

  final http.Client client;
  final Duration sessionTtl;
  final Duration timeout;
  final double threshold;

  final Map<String, _Session> _sessions = <String, _Session>{};

  static const Map<String, String> _clientHeader = <String, String>{
    'X-Emby-Authorization':
        'MediaBrowser Client="AniSere", Device="AniSere", DeviceId="anisere-app", Version="1.0"',
  };

  /// Forgets every login.
  void clearSessions() => _sessions.clear();

  Map<String, String> _tokenHeaders(_Session session) =>
      <String, String>{..._clientHeader, 'X-Emby-Token': session.token};

  String? _guestUser(List<dynamic> users) {
    for (final dynamic user in users) {
      if (user is Map<String, dynamic> && user['HasPassword'] == false && user['Name'] is String) {
        return user['Name'] as String;
      }
    }
    return null;
  }

  Future<_Session?> _login(BdixServer server) async {
    final _Session? cached = _sessions[server.id];
    if (cached != null && DateTime.now().difference(cached.created) < sessionTtl) {
      return cached;
    }
    final Uri base = server.baseUri;
    try {
      String? username = server.username;
      String password = server.password ?? '';
      if (username == null || username.isEmpty) {
        final List<dynamic> users = await getJsonList(
          client,
          base.resolve('Users/Public'),
          headers: _clientHeader,
        ).timeout(timeout);
        username = _guestUser(users);
        password = '';
      }
      if (username == null) {
        return null;
      }
      final Map<String, dynamic> json = await postJson(
        client,
        base.resolve('Users/AuthenticateByName'),
        <String, Object?>{'Username': username, 'Pw': password},
        headers: _clientHeader,
      ).timeout(timeout);
      final Object? token = json['AccessToken'];
      final Object? user = json['User'];
      final Object? userId = user is Map<String, dynamic> ? user['Id'] : null;
      if (token is! String || userId is! String) {
        return null;
      }
      final _Session session = _Session(token, userId, DateTime.now());
      _sessions[server.id] = session;
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<List<_Item>> _find(BdixServer server, _Session session, String title) async {
    final Uri uri = server.baseUri.resolve('Users/${session.userId}/Items').replace(
      queryParameters: <String, String>{
        'SearchTerm': title,
        'IncludeItemTypes': 'Movie,Series',
        'Recursive': 'true',
        'Limit': '15',
        'Fields': 'ProductionYear',
      },
    );
    try {
      final Map<String, dynamic> json =
          await getJson(client, uri, headers: _tokenHeaders(session)).timeout(timeout);
      final Object? items = json['Items'];
      if (items is! List<dynamic>) {
        return const <_Item>[];
      }
      return <_Item>[
        for (final dynamic item in items)
          if (item is Map<String, dynamic> && item['Id'] is String && item['Name'] is String)
            _Item(
              id: item['Id'] as String,
              name: item['Name'] as String,
              type: '${item['Type']}',
              year: item['ProductionYear'] is int ? item['ProductionYear'] as int : null,
            ),
      ];
    } catch (_) {
      return const <_Item>[];
    }
  }

  Future<List<Map<String, dynamic>>> _episodes(
    BdixServer server,
    _Session session,
    String seriesId,
  ) async {
    final Uri uri = server.baseUri.resolve('Shows/$seriesId/Episodes').replace(
      queryParameters: <String, String>{'UserId': session.userId},
    );
    try {
      final Map<String, dynamic> json =
          await getJson(client, uri, headers: _tokenHeaders(session)).timeout(timeout);
      final Object? items = json['Items'];
      if (items is! List<dynamic>) {
        return const <Map<String, dynamic>>[];
      }
      return <Map<String, dynamic>>[
        for (final dynamic item in items)
          if (item is Map<String, dynamic> && item['Id'] is String) item,
      ];
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  String _streamUrl(BdixServer server, _Session session, String itemId) {
    return server.baseUri.resolve('Videos/$itemId/stream').replace(
      queryParameters: <String, String>{
        'static': 'true',
        'api_key': session.token,
        'MediaSourceId': itemId,
      },
    ).toString();
  }

  String _two(int number) => number.toString().padLeft(2, '0');

  /// Finds [titles] on [server] and returns one match per movie or episode.
  Future<List<BdixMatch>> search(
    BdixServer server, {
    required List<String> titles,
    int? year,
    int? latencyMs,
  }) async {
    final _Session? session = await _login(server);
    if (session == null) {
      return const <BdixMatch>[];
    }
    final Map<String, _Hit> hits = <String, _Hit>{};
    final Set<String> seenTitles = <String>{};
    for (final String title in titles.take(3)) {
      if (title.trim().isEmpty || !seenTitles.add(title.trim().toLowerCase())) {
        continue;
      }
      for (final _Item item in await _find(server, session, title)) {
        double score = matchScore(item.name, title, year: year);
        final int? itemYear = item.year;
        if (itemYear != null && year != null && itemYear != year) {
          score -= 0.3;
        }
        if (score >= threshold) {
          final _Hit? existing = hits[item.id];
          if (existing == null || score > existing.score) {
            hits[item.id] = _Hit(item, score);
          }
        }
      }
      if (hits.isNotEmpty) {
        break;
      }
    }

    final List<_Hit> best = hits.values.toList()
      ..sort((_Hit a, _Hit b) => b.score.compareTo(a.score));
    final List<BdixMatch> matches = <BdixMatch>[];
    for (final _Hit hit in best.take(3)) {
      final _Item item = hit.item;
      if (item.type == 'Series') {
        for (final Map<String, dynamic> episode in await _episodes(server, session, item.id)) {
          final Object? season = episode['ParentIndexNumber'];
          final Object? number = episode['IndexNumber'];
          final String code = season is int && number is int ? 'S${_two(season)}E${_two(number)} ' : '';
          matches.add(
            BdixMatch(
              server: server,
              label: '${item.name}/$code${episode['Name'] ?? ''}'.trim(),
              url: _streamUrl(server, session, episode['Id'] as String),
              score: hit.score,
              latencyMs: latencyMs,
            ),
          );
        }
      } else {
        matches.add(
          BdixMatch(
            server: server,
            label: item.year == null ? item.name : '${item.name} (${item.year})',
            url: _streamUrl(server, session, item.id),
            score: hit.score,
            latencyMs: latencyMs,
          ),
        );
      }
    }
    return matches;
  }
}
