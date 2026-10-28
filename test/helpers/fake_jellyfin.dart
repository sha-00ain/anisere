import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) {
  return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

/// A pretend Jellyfin/Emby server.
///
/// - guest user `guest` (no password) and user `admin` (password): `Users/Public` lists both
/// - `alice` / `secret` can log in with a password
/// - search returns the movie "The Matrix" (1999), "The Matrix Reloaded" (2003) and the series
///   "Breaking Bad" with two episodes
///
/// Every request is added to [log] when it is given.
MockClient fakeJellyfin({List<http.Request>? log, bool guestAllowed = true}) {
  return MockClient((http.Request request) async {
    log?.add(request);
    final String path = request.url.path;
    if (request.method == 'GET' && path == '/Users/Public') {
      return _json(<dynamic>[
        if (guestAllowed) <String, dynamic>{'Id': 'u0', 'Name': 'guest', 'HasPassword': false},
        <String, dynamic>{'Id': 'u9', 'Name': 'admin', 'HasPassword': true},
      ]);
    }
    if (request.method == 'POST' && path == '/Users/AuthenticateByName') {
      final Map<String, dynamic> body = jsonDecode(request.body) as Map<String, dynamic>;
      final bool guest = body['Username'] == 'guest' && body['Pw'] == '';
      final bool alice = body['Username'] == 'alice' && body['Pw'] == 'secret';
      if (guest || alice) {
        return _json(<String, dynamic>{
          'AccessToken': 'tok',
          'User': <String, dynamic>{'Id': 'u1'},
        });
      }
      return _json(<String, dynamic>{'message': 'bad login'}, 401);
    }
    if (request.method == 'GET' && path == '/Users/u1/Items') {
      return _json(<String, dynamic>{
        'Items': <dynamic>[
          <String, dynamic>{'Id': 'm1', 'Name': 'The Matrix', 'Type': 'Movie', 'ProductionYear': 1999},
          <String, dynamic>{
            'Id': 'm2',
            'Name': 'The Matrix Reloaded',
            'Type': 'Movie',
            'ProductionYear': 2003,
          },
          <String, dynamic>{'Id': 's1', 'Name': 'Breaking Bad', 'Type': 'Series', 'ProductionYear': 2008},
        ],
      });
    }
    if (request.method == 'GET' && path == '/Shows/s1/Episodes') {
      return _json(<String, dynamic>{
        'Items': <dynamic>[
          <String, dynamic>{'Id': 'e1', 'Name': 'Pilot', 'ParentIndexNumber': 1, 'IndexNumber': 1},
          <String, dynamic>{
            'Id': 'e2',
            'Name': 'Cat in the Bag',
            'ParentIndexNumber': 1,
            'IndexNumber': 2,
          },
        ],
      });
    }
    if (request.method == 'GET' && path == '/System/Info/Public') {
      return _json(<String, dynamic>{
        'ServerName': 'Home',
        'Version': '10.9.0',
        'ProductName': 'Jellyfin Server',
        'Id': 'abc',
      });
    }
    return http.Response('not found', 404);
  });
}
