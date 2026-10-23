import 'package:anisere/features/bdix/data/cidr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('expandIpv4Range expands a /30 to its two usable hosts', () {
    expect(expandIpv4Range('10.0.0.0/30'), <String>['10.0.0.1', '10.0.0.2']);
  });

  test('expandIpv4Range handles single hosts, /31 and /32', () {
    expect(expandIpv4Range('10.0.0.5'), <String>['10.0.0.5']);
    expect(expandIpv4Range('10.0.0.4/31'), <String>['10.0.0.4', '10.0.0.5']);
    expect(expandIpv4Range('10.0.0.9/32'), <String>['10.0.0.9']);
  });

  test('expandIpv4Range expands a /24 without network and broadcast addresses', () {
    final List<String>? hosts = expandIpv4Range('10.0.0.0/24');

    expect(hosts, isNotNull);
    expect(hosts!.length, 254);
    expect(hosts.first, '10.0.0.1');
    expect(hosts.last, '10.0.0.254');
    expect(expandIpv4Range('10.0.0.77/24')!.first, '10.0.0.1');
  });

  test('expandIpv4Range refuses ranges that are too big', () {
    expect(expandIpv4Range('10.0.0.0/22')!.length, 1022);
    expect(expandIpv4Range('10.0.0.0/21'), isNull);
    expect(expandIpv4Range('10.0.0.0/0'), isNull);
  });

  test('expandIpv4Range rejects invalid input', () {
    expect(expandIpv4Range(''), isNull);
    expect(expandIpv4Range('abc'), isNull);
    expect(expandIpv4Range('300.1.1.1'), isNull);
    expect(expandIpv4Range('1.2.3'), isNull);
    expect(expandIpv4Range('1.2.3.4/33'), isNull);
    expect(expandIpv4Range('1.2.3.4/x'), isNull);
    expect(expandIpv4Range('1.2.3.4/8/8'), isNull);
  });

  test('parseScanTargets mixes ranges and hosts and reports invalid tokens', () {
    final ({List<String> hosts, List<String> invalid}) result =
        parseScanTargets('10.0.0.0/30, 10.0.0.1 bad 1.2.3.4/8\n10.0.1.5');

    expect(result.hosts, <String>['10.0.0.1', '10.0.0.2', '10.0.1.5']);
    expect(result.invalid, <String>['bad', '1.2.3.4/8']);
  });

  test('parseScanTargets stops at the total limit', () {
    final ({List<String> hosts, List<String> invalid}) result =
        parseScanTargets('10.0.0.0/24 10.0.1.0/24', maxTotal: 300);

    expect(result.hosts.length, 254);
    expect(result.invalid, <String>['10.0.1.0/24']);
  });

  test('parsePorts keeps valid unique ports and falls back to 80', () {
    expect(parsePorts('80, 8080;80 99999 x'), <int>[80, 8080]);
    expect(parsePorts(''), <int>[80]);
    expect(parsePorts('nope', fallback: <int>[8096]), <int>[8096]);
  });
}
