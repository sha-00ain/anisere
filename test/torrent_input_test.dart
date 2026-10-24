import 'package:anisere/features/torrent/domain/torrent_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String hash = 'a' * 40;

  test('isValidMagnet needs the magnet scheme and a torrent hash', () {
    expect(isValidMagnet('magnet:?xt=urn:btih:$hash'), isTrue);
    expect(isValidMagnet('  MAGNET:?XT=URN:BTIH:$hash&dn=Demo  '), isTrue);
    expect(isValidMagnet('magnet:?xt=urn:btih:${'B' * 32}'), isTrue);
    expect(isValidMagnet('magnet:?dn=No+hash'), isFalse);
    expect(isValidMagnet('magnet:?xt=urn:btih:abc'), isFalse);
    expect(isValidMagnet('https://example.com/a.torrent'), isFalse);
    expect(isValidMagnet(''), isFalse);
  });

  test('classifyTorrentInput tells magnets, torrent links and rubbish apart', () {
    expect(classifyTorrentInput('magnet:?xt=urn:btih:$hash'), TorrentInputKind.magnet);
    expect(
      classifyTorrentInput(' https://example.com/files/demo.torrent '),
      TorrentInputKind.torrentUrl,
    );
    expect(classifyTorrentInput('http://10.0.0.5/demo.torrent'), TorrentInputKind.torrentUrl);
    expect(classifyTorrentInput('hello world'), TorrentInputKind.invalid);
    expect(classifyTorrentInput('ftp://example.com/a.torrent'), TorrentInputKind.invalid);
    expect(classifyTorrentInput('magnet:?dn=No+hash'), TorrentInputKind.invalid);
  });

  test('magnetName reads and decodes the display name', () {
    expect(
      magnetName('magnet:?xt=urn:btih:$hash&dn=My+Movie%20(2020)&tr=udp%3A%2F%2Ftracker'),
      'My Movie (2020)',
    );
    expect(magnetName('magnet:?xt=urn:btih:$hash'), isNull);
    expect(magnetName('magnet:?xt=urn:btih:$hash&dn='), isNull);
  });
}
