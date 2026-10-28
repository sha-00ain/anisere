import 'dart:convert';
import 'dart:io';

import 'package:anisere/features/bdix/data/bdix_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseCatalog normalises, de-duplicates and drops non-http links', () {
    final List<CatalogCandidate> result = parseCatalog(<dynamic>[
      <String, dynamic>{
        'number': 1,
        'name': 'ACME NET FTP SERVER',
        'links': <dynamic>[
          'http://10.0.0.5',
          'http://10.0.0.5/',
          'https://www.acme.example',
          'http://emby.acme.example:8096',
          'http://srv.acme.example/FTP-1',
          'ftp://10.0.0.9',
          5,
        ],
      },
      <String, dynamic>{
        'name': 'Other',
        'links': <dynamic>['http://10.0.0.5'],
      },
      'junk',
      <String, dynamic>{'name': 'No links'},
    ]);

    expect(
      result.map((CatalogCandidate c) => c.uri.toString()),
      <String>[
        'http://10.0.0.5/',
        'https://www.acme.example/',
        'http://emby.acme.example:8096/',
        'http://srv.acme.example/FTP-1/',
      ],
    );
    expect(result.first.isp, 'ACME NET');
    expect(result.first.name, 'ACME NET • 10.0.0.5');
    expect(result[2].name, 'ACME NET • emby.acme.example:8096');
    expect(result.last.name, 'ACME NET • srv.acme.example/FTP-1');
  });

  test('parseCatalog returns nothing for input that is not a list', () {
    expect(parseCatalog(null), isEmpty);
    expect(parseCatalog(<String, dynamic>{'servers': <dynamic>[]}), isEmpty);
  });

  test('the shipped catalog file parses into hundreds of http(s) candidates', () {
    final Object? json = jsonDecode(File('assets/bdix_catalog.json').readAsStringSync());

    final List<CatalogCandidate> candidates = parseCatalog(json);

    expect(candidates.length, greaterThan(500));
    for (final CatalogCandidate candidate in candidates) {
      expect(candidate.uri.scheme, anyOf('http', 'https'));
      expect(candidate.uri.host, isNotEmpty);
    }
    expect(candidates.map((CatalogCandidate c) => c.uri.toString()).toSet().length, candidates.length);
  });
}
