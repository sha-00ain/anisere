import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizeBaseUrl adds the scheme and a trailing slash and keeps the port', () {
    expect(normalizeBaseUrl('10.0.0.5'), 'http://10.0.0.5/');
    expect(normalizeBaseUrl('  http://10.0.0.5:8080 '), 'http://10.0.0.5:8080/');
    expect(normalizeBaseUrl('https://Example.com/files'), 'https://example.com/files/');
  });

  test('normalizeBaseUrl rejects unusable input', () {
    expect(normalizeBaseUrl(''), isNull);
    expect(normalizeBaseUrl('   '), isNull);
    expect(normalizeBaseUrl('ftp://10.0.0.5/'), isNull);
    expect(normalizeBaseUrl('http://'), isNull);
  });

  test('normalizePaths cleans, de-duplicates and defaults to the root', () {
    expect(
      normalizePaths(<String>['Movies', ' /Series/ ', '', 'Movies/']),
      <String>['/Movies/', '/Series/'],
    );
    expect(normalizePaths(<String>[]), <String>['/']);
  });

  test('tryCreate uses the host as the default name and exposes host and port', () {
    final BdixServer? server = BdixServer.tryCreate(name: '', url: '10.0.0.5:8080');

    expect(server, isNotNull);
    expect(server!.name, '10.0.0.5');
    expect(server.baseUrl, 'http://10.0.0.5:8080/');
    expect(server.id, server.baseUrl);
    expect(server.host, '10.0.0.5');
    expect(server.port, 8080);
    expect(BdixServer.tryCreate(name: 'a', url: 'http://10.0.0.5/')!.port, 80);
    expect(BdixServer.tryCreate(name: 'a', url: 'https://10.0.0.5/')!.port, 443);
    expect(BdixServer.tryCreate(name: 'a', url: 'not a url ://'), isNull);
  });

  test('a server survives a JSON round trip', () {
    final BdixServer original = BdixServer.tryCreate(
      name: 'Lab',
      url: 'http://10.0.0.5/',
      paths: <String>['/Movies/', '/Series/'],
      enabled: false,
      origin: BdixOrigin.scan,
    )!;

    final BdixServer? copy = BdixServer.fromJson(original.toJson());

    expect(copy, isNotNull);
    expect(copy!.name, 'Lab');
    expect(copy.baseUrl, original.baseUrl);
    expect(copy.paths, <String>['/Movies/', '/Series/']);
    expect(copy.enabled, isFalse);
    expect(copy.origin, BdixOrigin.scan);
  });

  test('parseServerList accepts an object or a bare array and skips bad entries', () {
    final List<BdixServer> fromObject = parseServerList(<String, dynamic>{
      'servers': <dynamic>[
        <String, dynamic>{'name': 'A', 'url': '10.0.0.1'},
        <String, dynamic>{'name': 'no url'},
        5,
        <String, dynamic>{'url': 'ftp://10.0.0.9/'},
      ],
    });
    final List<BdixServer> fromArray = parseServerList(<dynamic>[
      <String, dynamic>{'url': '10.0.0.2'},
    ]);

    expect(fromObject.length, 1);
    expect(fromObject.single.name, 'A');
    expect(fromObject.single.origin, BdixOrigin.imported);
    expect(fromArray.single.baseUrl, 'http://10.0.0.2/');
    expect(parseServerList(null), isEmpty);
    expect(parseServerList('text'), isEmpty);
  });

  test('encodeServers and decodeServers round trip and tolerate bad input', () {
    final List<BdixServer> servers = <BdixServer>[
      BdixServer.tryCreate(name: 'A', url: '10.0.0.1')!,
      BdixServer.tryCreate(name: 'B', url: '10.0.0.2', origin: BdixOrigin.scan)!,
    ];

    final List<BdixServer> decoded = decodeServers(encodeServers(servers));

    expect(decoded.map((BdixServer s) => s.id), servers.map((BdixServer s) => s.id));
    expect(decoded.last.origin, BdixOrigin.scan);
    expect(decodeServers('this is not json'), isEmpty);
  });

  test('kind and login survive a JSON round trip and an empty login is dropped', () {
    final BdixServer server = BdixServer.tryCreate(
      name: 'Media',
      url: '10.0.0.7:8096',
      kind: BdixKind.mediaServer,
      username: ' alice ',
      password: 'secret',
    )!;
    final BdixServer plain = BdixServer.tryCreate(
      name: 'Files',
      url: '10.0.0.5',
      username: '   ',
      password: '',
    )!;

    final BdixServer? copy = BdixServer.fromJson(server.toJson());

    expect(copy!.kind, BdixKind.mediaServer);
    expect(copy.username, 'alice');
    expect(copy.password, 'secret');
    expect(plain.kind, BdixKind.listing);
    expect(plain.username, isNull);
    expect(plain.password, isNull);
    expect(plain.toJson().containsKey('username'), isFalse);
    expect(server.copyWith(enabled: false).kind, BdixKind.mediaServer);
  });

  test('an old saved list without a kind is read as file listings', () {
    final List<BdixServer> servers = decodeServers(
      '{"servers":[{"name":"Old","url":"http://10.0.0.5/","enabled":true,"origin":"user"}]}',
    );

    expect(servers.single.kind, BdixKind.listing);
  });
}
