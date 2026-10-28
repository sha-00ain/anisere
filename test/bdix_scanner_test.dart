import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:anisere/features/bdix/data/bdix_scanner.dart';
import 'package:anisere/features/bdix/domain/bdix_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const String listing = '<html><head><title>Index of /</title></head><body></body></html>';

  test('adds only hosts whose home page is a directory listing', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.host == '10.0.0.2') {
        return http.Response(listing, 200);
      }
      return http.Response('<html><title>Router login</title></html>', 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async {
        return host == '10.0.0.4' ? null : const Duration(milliseconds: 3);
      },
    );
    final List<BdixServer> announced = <BdixServer>[];
    int lastDone = 0;

    final List<BdixServer> result = await scanner.scan(
      hosts: <String>['10.0.0.1', '10.0.0.2', '10.0.0.3', '10.0.0.4'],
      ports: <int>[80],
      onFound: announced.add,
      onProgress: (int done, int total, int found) => lastDone = done,
    );

    expect(result.length, 1);
    expect(result.single.baseUrl, 'http://10.0.0.2/');
    expect(result.single.name, '10.0.0.2');
    expect(result.single.origin, BdixOrigin.scan);
    expect(announced.length, 1);
    expect(lastDone, 4);
  });

  test('keeps a non-default port in the address and name', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response(listing, 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 1),
    );

    final List<BdixServer> result =
        await scanner.scan(hosts: <String>['10.0.0.2'], ports: <int>[8080]);

    expect(result.single.baseUrl, 'http://10.0.0.2:8080/');
    expect(result.single.name, '10.0.0.2:8080');
  });

  test('ignores error statuses and failing requests', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.host == '10.0.0.1') {
        return http.Response(listing, 403);
      }
      throw http.ClientException('reset');
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 1),
    );

    final List<BdixServer> result =
        await scanner.scan(hosts: <String>['10.0.0.1', '10.0.0.2'], ports: <int>[80]);

    expect(result, isEmpty);
  });

  test('a cancelled scan does not start any check', () async {
    int checks = 0;
    final MockClient client = MockClient((http.Request request) async {
      return http.Response(listing, 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async {
        checks++;
        return const Duration(milliseconds: 1);
      },
    );
    final ScanCancelToken token = ScanCancelToken()..cancel();

    final List<BdixServer> result = await scanner.scan(
      hosts: <String>['10.0.0.1', '10.0.0.2'],
      ports: <int>[80],
      cancel: token,
    );

    expect(result, isEmpty);
    expect(checks, 0);
  });

  test('scanCandidates keeps listing servers and names them after the ISP', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.host == '10.0.0.2') {
        return http.Response(listing, 200);
      }
      return http.Response('<html><title>Home</title></html>', 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async {
        return host == '10.0.0.3' ? null : const Duration(milliseconds: 2);
      },
    );
    final List<CatalogCandidate> candidates = parseCatalog(<dynamic>[
      <String, dynamic>{
        'name': 'ACME FTP SERVER',
        'links': <dynamic>['http://10.0.0.1', 'http://10.0.0.2/FTP', 'http://10.0.0.3'],
      },
    ]);
    int lastDone = 0;

    final List<BdixServer> result = await scanner.scanCandidates(
      candidates: candidates,
      onProgress: (int done, int total, int found) => lastDone = done,
    );

    expect(result.length, 1);
    expect(result.single.baseUrl, 'http://10.0.0.2/FTP/');
    expect(result.single.name, 'ACME • 10.0.0.2/FTP');
    expect(result.single.origin, BdixOrigin.scan);
    expect(lastDone, 3);
  });

  test('a listing marker after the first 8 KB is not seen', () async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response('${'x' * 9000}<title>Index of /</title>', 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 1),
    );

    final List<BdixServer> result =
        await scanner.scan(hosts: <String>['10.0.0.2'], ports: <int>[80]);

    expect(result, isEmpty);
  });

  test('finds a Jellyfin server that is not a file listing', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path == '/System/Info/Public') {
        return http.Response(
          '{"ServerName":"Home","Version":"10.9.0","ProductName":"Jellyfin Server","Id":"abc"}',
          200,
        );
      }
      return http.Response('<html><title>Jellyfin</title></html>', 200);
    });
    final BdixScanner scanner = BdixScanner(
      client: client,
      connect: (String host, int port, Duration timeout) async => const Duration(milliseconds: 1),
    );

    final List<BdixServer> result =
        await scanner.scan(hosts: <String>['10.0.0.7'], ports: <int>[8096]);

    expect(result.single.baseUrl, 'http://10.0.0.7:8096/');
    expect(result.single.name, '10.0.0.7:8096 (Jellyfin)');
    expect(result.single.kind, BdixKind.mediaServer);
    expect(result.single.origin, BdixOrigin.scan);
  });
}
