import 'dart:convert';

import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/internet_archive_service.dart';
import 'package:anisere/features/sources/data/internet_archive_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_source.dart';

http.Response _json(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

MockClient _archive({
  required List<Map<String, dynamic>> docs,
  Map<String, List<String>> files = const <String, List<String>>{},
  void Function(Uri uri)? onSearch,
}) {
  return MockClient((http.Request request) async {
    if (request.url.path == '/advancedsearch.php') {
      onSearch?.call(request.url);
      return _json(<String, dynamic>{
        'response': <String, dynamic>{'docs': docs},
      });
    }
    if (request.url.path.startsWith('/metadata/')) {
      final String identifier = request.url.path.substring('/metadata/'.length);
      final List<String>? names = files[identifier];
      if (names == null) {
        return http.Response('{}', 404);
      }
      return _json(<String, dynamic>{
        'files': <Map<String, dynamic>>[
          for (final String name in names) <String, dynamic>{'name': name},
        ],
      });
    }
    return http.Response('not found', 404);
  });
}

void main() {
  test('search sends a movies title query and reads titles, lists and years', () async {
    late Uri requested;
    final InternetArchiveService service = InternetArchiveService(
      client: _archive(
        docs: <Map<String, dynamic>>[
          <String, dynamic>{'identifier': 'matrix-1999', 'title': 'The Matrix', 'year': '1999'},
          <String, dynamic>{'identifier': 'other', 'title': <String>['Other Film']},
          <String, dynamic>{'title': 'No identifier'},
        ],
        onSearch: (Uri uri) => requested = uri,
      ),
    );

    final List<ArchiveItem> items = await service.search('The "Matrix"');

    expect(items.map((ArchiveItem i) => i.identifier), <String>['matrix-1999', 'other']);
    expect(items.first.year, 1999);
    expect(items.last.title, 'Other Film');
    expect(requested.queryParameters['q'], 'title:("The  Matrix") AND mediatype:(movies)');
    expect(requested.queryParametersAll['fl[]'], <String>['identifier', 'title', 'year']);
    expect(requested.queryParameters['output'], 'json');
  });

  test('videoFiles keeps the best format of each video, sorted', () async {
    final InternetArchiveService service = InternetArchiveService(
      client: _archive(
        docs: const <Map<String, dynamic>>[],
        files: <String, List<String>>{
          'matrix-1999': <String>[
            'Movie.ogv',
            'Movie.mp4',
            'Movie.mkv',
            'extras/Trailer.webm',
            'Movie.jpg',
            'Movie_meta.xml',
          ],
        },
      ),
    );

    final List<ArchiveFile> files = await service.videoFiles('matrix-1999');

    expect(files.map((ArchiveFile f) => f.name), <String>['Movie.mp4', 'extras/Trailer.webm']);
    expect(files.first.url, 'https://archive.org/download/matrix-1999/Movie.mp4');
    expect(files.last.url, 'https://archive.org/download/matrix-1999/extras/Trailer.webm');
  });

  test('the provider returns the video files of the matching item only', () async {
    final InternetArchiveSourceProvider provider = InternetArchiveSourceProvider(
      service: InternetArchiveService(
        client: _archive(
          docs: <Map<String, dynamic>>[
            <String, dynamic>{'identifier': 'matrix-1999', 'title': 'The Matrix', 'year': '1999'},
            <String, dynamic>{'identifier': 'other', 'title': 'Other Film'},
          ],
          files: <String, List<String>>{
            'matrix-1999': <String>['The.Matrix.mp4'],
            'other': <String>['Other.mp4'],
          },
        ),
      ),
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);

    expect(streams.length, 1);
    expect(streams.single.label, 'The Matrix');
    expect(streams.single.url, 'https://archive.org/download/matrix-1999/The.Matrix.mp4');
  });

  test('a hit from another year or with another title is not used', () async {
    final InternetArchiveSourceProvider provider = InternetArchiveSourceProvider(
      service: InternetArchiveService(
        client: _archive(
          docs: <Map<String, dynamic>>[
            <String, dynamic>{'identifier': 'matrix-2003', 'title': 'The Matrix', 'year': '2003'},
          ],
          files: <String, List<String>>{
            'matrix-2003': <String>['The.Matrix.mp4'],
          },
        ),
      ),
    );

    expect(await provider.resolve(demoMedia), isEmpty);
    expect(
      await provider.resolve(
        const MediaModel(
          source: MetadataSource.tmdb,
          type: MediaType.movie,
          sourceId: 1,
          title: 'Frozen',
        ),
      ),
      isEmpty,
    );
  });

  test('the provider has the expected id, priority and a longer timeout', () {
    final InternetArchiveSourceProvider provider = InternetArchiveSourceProvider(
      service: InternetArchiveService(client: _archive(docs: const <Map<String, dynamic>>[])),
    );

    expect(provider.id, 'internet-archive');
    expect(provider.priority, 20);
    expect(provider.timeout, greaterThan(const Duration(seconds: 4)));
  });
}
