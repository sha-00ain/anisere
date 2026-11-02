import 'dart:io';

import 'package:anisere/core/cache/image_disk_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _image(List<int> bytes) {
  return http.Response.bytes(bytes, 200, headers: <String, String>{'content-type': 'image/jpeg'});
}

void main() {
  late Directory temp;
  late Directory folder;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('anisere_cache_test_');
    folder = Directory('${temp.path}${Platform.pathSeparator}images');
  });

  tearDown(() {
    if (temp.existsSync()) {
      temp.deleteSync(recursive: true);
    }
  });

  test('imageCacheKey is a stable 16 character hex name that differs per address', () {
    final String a = imageCacheKey('http://example.com/a.jpg');

    expect(a, imageCacheKey('http://example.com/a.jpg'));
    expect(a.length, 16);
    expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(a), isTrue);
    expect(a, isNot(imageCacheKey('http://example.com/b.jpg')));
  });

  test('downloads an image once and serves it from disk afterwards', () async {
    int requests = 0;
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async {
        requests++;
        return _image(<int>[1, 2, 3, 4]);
      }),
      directory: folder,
    );

    final File? first = await cache.fetch('http://example.com/a.jpg');
    final File? second = await cache.fetch('http://example.com/a.jpg');

    expect(first, isNotNull);
    expect(first!.readAsBytesSync(), <int>[1, 2, 3, 4]);
    expect(second!.path, first.path);
    expect(requests, 1);
  });

  test('several callers for the same address share one download', () async {
    int requests = 0;
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _image(<int>[9, 9]);
      }),
      directory: folder,
    );

    final List<File?> files = await Future.wait(<Future<File?>>[
      cache.fetch('http://example.com/a.jpg'),
      cache.fetch('http://example.com/a.jpg'),
      cache.fetch('http://example.com/a.jpg'),
    ]);

    expect(requests, 1);
    expect(files.every((File? f) => f != null), isTrue);
  });

  test('anything that is not a usable image gives null and writes nothing', () async {
    final Map<String, http.Response> answers = <String, http.Response>{
      'http://example.com/missing.jpg': http.Response('nope', 404),
      'http://example.com/empty.jpg': _image(<int>[]),
      'http://example.com/page.jpg': http.Response('<html>login</html>', 200),
      'http://example.com/huge.jpg': _image(List<int>.filled(50, 1)),
    };
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async => answers[request.url.toString()]!),
      directory: folder,
      maxFileBytes: 10,
    );

    for (final String url in answers.keys) {
      expect(await cache.fetch(url), isNull, reason: url);
    }
    expect(await cache.fetch('ftp://example.com/a.jpg'), isNull);
    expect(await cache.fetch(''), isNull);
    expect(await cache.sizeOnDisk(), 0);
  });

  test('a network failure gives null', () async {
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async {
        throw http.ClientException('reset');
      }),
      directory: folder,
    );

    expect(await cache.fetch('http://example.com/a.jpg'), isNull);
  });

  test('a file older than maxAge is downloaded again', () async {
    int requests = 0;
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async {
        requests++;
        return _image(<int>[requests]);
      }),
      directory: folder,
    );

    final File? first = await cache.fetch('http://example.com/a.jpg');
    first!.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 30)));
    final File? again = await cache.fetch('http://example.com/a.jpg');

    expect(requests, 2);
    expect(again!.readAsBytesSync(), <int>[2]);
  });

  test('trim removes the oldest files until the folder is small enough', () async {
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async => _image(List<int>.filled(60, 7))),
      directory: folder,
      maxBytes: 100,
    );
    final File a = (await cache.fetch('http://example.com/a.jpg'))!;
    final File b = (await cache.fetch('http://example.com/b.jpg'))!;
    final File c = (await cache.fetch('http://example.com/c.jpg'))!;
    final DateTime now = DateTime.now();
    a.setLastModifiedSync(now.subtract(const Duration(minutes: 3)));
    b.setLastModifiedSync(now.subtract(const Duration(minutes: 2)));
    c.setLastModifiedSync(now.subtract(const Duration(minutes: 1)));

    await cache.trim();

    expect(a.existsSync(), isFalse);
    expect(b.existsSync(), isFalse);
    expect(c.existsSync(), isTrue);
    expect(await cache.sizeOnDisk(), 60);
  });

  test('clear deletes everything and reports the freed bytes', () async {
    final ImageDiskCache cache = ImageDiskCache(
      client: MockClient((http.Request request) async => _image(List<int>.filled(40, 3))),
      directory: folder,
    );
    await cache.fetch('http://example.com/a.jpg');
    await cache.fetch('http://example.com/b.jpg');
    expect(await cache.sizeOnDisk(), 80);

    final int freed = await cache.clear();

    expect(freed, 80);
    expect(await cache.sizeOnDisk(), 0);
    expect(folder.existsSync(), isFalse);
  });
}
