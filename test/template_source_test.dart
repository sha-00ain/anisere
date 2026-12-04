import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/template_source.dart';
import 'package:anisere/features/sources/domain/source_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_source.dart';

void main() {
  test('fillTemplate fills the known placeholders', () {
    expect(
      fillTemplate('http://nas/{title} ({year}).mp4', demoMedia),
      'http://nas/The%20Matrix%20(1999).mp4',
    );
    expect(fillTemplate('http://nas/{titleSlug}/{type}/{id}', demoMedia), 'http://nas/the-matrix/movie/603');
    expect(fillTemplate('http://api/{tmdbId}', demoMedia), 'http://api/603');
    expect(
      fillTemplate(
        'http://nas/{titleSlug}',
        const MediaModel(
          source: MetadataSource.tmdb,
          type: MediaType.movie,
          sourceId: 1,
          title: 'Spider-Man: No Way Home',
        ),
      ),
      'http://nas/spider-man-no-way-home',
    );
  });

  test('fillTemplate gives null when a value is missing or the placeholder is unknown', () {
    expect(fillTemplate('http://api/{anilistId}', demoMedia), isNull);
    expect(fillTemplate('http://api/{malId}', demoMedia), isNull);
    expect(fillTemplate('http://api/{foo}', demoMedia), isNull);
    expect(
      fillTemplate(
        'http://nas/{title} ({year}).mp4',
        const MediaModel(
          source: MetadataSource.tmdb,
          type: MediaType.movie,
          sourceId: 1,
          title: 'No Year',
        ),
      ),
      isNull,
    );
  });

  test('resolve keeps the addresses the server answers and sends the headers', () async {
    final List<http.Request> seen = <http.Request>[];
    final MockClient client = MockClient((http.Request request) async {
      seen.add(request);
      final String url = request.url.toString();
      if (request.method == 'HEAD') {
        if (url == 'http://nas/The%20Matrix%20(1999).mp4') {
          return http.Response('', 200);
        }
        if (url.startsWith('http://nas2/')) {
          return http.Response('', 405);
        }
        return http.Response('', 404);
      }
      if (request.method == 'GET' && request.headers['Range'] == 'bytes=0-0') {
        return http.Response('x', 206);
      }
      return http.Response('', 500);
    });
    final TemplateSourceProvider provider = TemplateSourceProvider(
      id: 'home',
      name: 'Home',
      client: client,
      headers: const <String, String>{'X-Token': 'abc'},
      urls: const <String>[
        'http://nas/{title} ({year}).mp4',
        'http://nas/{title} ({year}).mkv',
        'http://nas2/{titleSlug}.mp4',
      ],
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);

    expect(streams.map((SourceStream s) => s.url), <String>[
      'http://nas/The%20Matrix%20(1999).mp4',
      'http://nas2/the-matrix.mp4',
    ]);
    expect(streams.first.label, 'Home');
    expect(streams.first.headers['X-Token'], 'abc');
    expect(seen.first.headers['X-Token'], 'abc');
  });

  test('resolve skips templates that need a value the title does not have', () async {
    final MockClient client = MockClient((http.Request request) async => http.Response('', 200));
    final TemplateSourceProvider provider = TemplateSourceProvider(
      id: 'home',
      name: 'Home',
      client: client,
      urls: const <String>['http://nas/{title} ({year}).mp4', 'http://nas/{title}.mp4'],
    );

    final List<SourceStream> streams = await provider.resolve(
      const MediaModel(source: MetadataSource.tmdb, type: MediaType.movie, sourceId: 1, title: 'No Year'),
    );

    expect(streams.map((SourceStream s) => s.url), <String>['http://nas/No%20Year.mp4']);
  });

  test('a failing server means no stream, not an error', () async {
    final MockClient client = MockClient((http.Request request) async {
      throw http.ClientException('reset');
    });
    final TemplateSourceProvider provider = TemplateSourceProvider(
      id: 'home',
      name: 'Home',
      client: client,
      urls: const <String>['http://nas/{title}.mp4'],
    );

    expect(await provider.resolve(demoMedia), isEmpty);
  });

  test('parseTemplateSources reads options and skips bad entries', () {
    final MockClient client = MockClient((http.Request request) async => http.Response('', 200));

    final List<SourceProvider> providers = parseTemplateSources(
      <String, dynamic>{
        'sources': <dynamic>[
          <String, dynamic>{
            'id': 'nas',
            'name': 'My NAS',
            'priority': 5,
            'timeoutSeconds': 3,
            'types': <dynamic>['movie', 'anime'],
            'headers': <String, dynamic>{'X-Token': 'abc'},
            'urls': <dynamic>['http://nas/{title}.mp4', ' ', 5],
          },
          <String, dynamic>{'name': 'no id', 'urls': <dynamic>['http://x/{title}']},
          <String, dynamic>{'id': 'no-urls', 'urls': <dynamic>[]},
          'junk',
        ],
      },
      client,
    );

    expect(providers.length, 1);
    final TemplateSourceProvider nas = providers.single as TemplateSourceProvider;
    expect(nas.id, 'nas');
    expect(nas.name, 'My NAS');
    expect(nas.priority, 5);
    expect(nas.timeout, const Duration(seconds: 3));
    expect(nas.urls, <String>['http://nas/{title}.mp4']);
    expect(nas.headers['X-Token'], 'abc');
    expect(nas.types, <MediaType>[MediaType.movie, MediaType.anime]);
    expect(nas.supports(demoMedia), isTrue);
    expect(
      nas.supports(
        const MediaModel(source: MetadataSource.tmdb, type: MediaType.series, sourceId: 1, title: 'Show'),
      ),
      isFalse,
    );
    expect(parseTemplateSources(null, client), isEmpty);
  });

  test('a page template is opened and its video link is used', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.toString() == 'http://nas/watch/the-matrix.html') {
        return http.Response('<video><source src="/files/matrix.mp4"></video>', 200);
      }
      return http.Response('not found', 404);
    });
    final TemplateSourceProvider provider = TemplateSourceProvider(
      id: 'portal',
      name: 'Portal',
      client: client,
      isPage: true,
      urls: const <String>['http://nas/watch/{titleSlug}.html', 'http://nas/other/{titleSlug}.html'],
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);

    expect(streams.map((SourceStream s) => s.url), <String>['http://nas/files/matrix.mp4']);
    expect(streams.single.headers['Referer'], 'http://nas/');
  });

  test('parseTemplateSources reads the page option', () {
    final MockClient client = MockClient((http.Request request) async => http.Response('', 200));

    final List<SourceProvider> providers = parseTemplateSources(
      <dynamic>[
        <String, dynamic>{
          'id': 'portal',
          'page': true,
          'urls': <dynamic>['http://nas/{titleSlug}'],
        },
        <String, dynamic>{
          'id': 'files',
          'urls': <dynamic>['http://nas/{titleSlug}.mp4'],
        },
      ],
      client,
    );

    expect((providers[0] as TemplateSourceProvider).isPage, isTrue);
    expect((providers[1] as TemplateSourceProvider).isPage, isFalse);
  });
  test('direct FTP templates are returned without an HTTP probe', () async {
    final MockClient client = MockClient((http.Request request) async {
      fail('FTP URLs must not be sent through the HTTP client');
    });
    final TemplateSourceProvider provider = TemplateSourceProvider(
      id: 'ftp-library',
      name: 'FTP Library',
      client: client,
      urls: const <String>['ftp://media.example.com/Movies/{titleSlug}.mkv'],
    );

    final List<SourceStream> streams = await provider.resolve(demoMedia);
    expect(streams, hasLength(1));
    expect(streams.single.url, 'ftp://media.example.com/Movies/the-matrix.mkv');
  });

}
