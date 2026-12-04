import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/hindilinks4u_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('HindiLinks4u resolves a public movie page without proxy relays', () async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.queryParameters['s'] == 'Test Movie') {
        return http.Response(
          '<div class="ml-item"><a class="ml-mask" href="https://hindilinks4u.chat/test-movie/" title="Test Movie (2024)">Watch</a></div>',
          200,
        );
      }
      if (request.url.path == '/test-movie/') {
        return http.Response(
          '<iframe src="https://embedhost.example/embed-abcdefghijk.html"></iframe>',
          200,
        );
      }
      if (request.url.host == 'embedhost.example') {
        return http.Response(
          '<script>file: "https://cdn.example/master.m3u8"</script>',
          200,
        );
      }
      return http.Response('not found', 404);
    });
    addTearDown(client.close);

    const MediaModel movie = MediaModel(
      source: MetadataSource.tmdb,
      type: MediaType.movie,
      sourceId: 123,
      title: 'Test Movie',
      year: 2024,
    );
    final HindiLinks4uSourceProvider provider =
        HindiLinks4uSourceProvider(client: client);

    final streams = await provider.resolve(movie);
    expect(streams, hasLength(1));
    expect(streams.single.url, 'https://cdn.example/master.m3u8');
    expect(streams.single.format, 'HLS');
    expect(streams.single.headers['Referer'],
        'https://embedhost.example/embed-abcdefghijk.html');
  });

  test('HindiLinks4u does not support series or AniList-only titles', () {
    final MockClient client = MockClient((http.Request request) async =>
        http.Response('', 404));
    addTearDown(client.close);
    final HindiLinks4uSourceProvider provider =
        HindiLinks4uSourceProvider(client: client);

    const MediaModel series = MediaModel(
      source: MetadataSource.tmdb,
      type: MediaType.series,
      sourceId: 10,
      title: 'Series',
    );
    const MediaModel anime = MediaModel(
      source: MetadataSource.anilist,
      type: MediaType.anime,
      sourceId: 20,
      title: 'Anime',
    );
    expect(provider.supports(series), isFalse);
    expect(provider.supports(anime), isFalse);
  });
}
