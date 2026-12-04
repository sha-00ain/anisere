import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/sources/data/embed_catalog_sources.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VidNestSourceProvider', () {
    const VidNestSourceProvider provider = VidNestSourceProvider();

    test('builds a TMDB movie embed route', () async {
      const MediaModel movie = MediaModel(
        source: MetadataSource.tmdb,
        type: MediaType.movie,
        sourceId: 324857,
        title: 'Movie',
      );

      final streams = await provider.resolve(movie);
      expect(streams, hasLength(1));
      expect(streams.single.url, 'https://vidnest.fun/movie/324857');
      expect(streams.single.isEmbed, isTrue);
    });

    test('passes selected TMDB TV season and episode', () async {
      const MediaModel episode = MediaModel(
        source: MetadataSource.tmdb,
        type: MediaType.series,
        sourceId: 94997,
        title: 'Series',
        seasonNumber: 2,
        episodeNumber: 4,
      );

      final streams = await provider.resolve(episode);
      expect(streams.single.url, 'https://vidnest.fun/tv/94997/2/4');
    });

    test('uses the AniList id and offers both the sub and the dub of an anime', () async {
      const MediaModel anime = MediaModel(
        source: MetadataSource.anilist,
        type: MediaType.anime,
        sourceId: 154587,
        title: 'Anime',
        episodeNumber: 3,
      );

      final streams = await provider.resolve(anime);
      expect(streams.map((s) => s.url), <String>[
        'https://vidnest.fun/anime/154587/3/sub',
        'https://vidnest.fun/anime/154587/3/dub',
      ]);
      expect(streams.map((s) => s.audio), <String?>['sub', 'dub']);
    });
  });

  group('VixsrcSourceProvider', () {
    const VixsrcSourceProvider provider = VixsrcSourceProvider();

    test('builds a movie embed route', () async {
      const MediaModel movie = MediaModel(
        source: MetadataSource.tmdb,
        type: MediaType.movie,
        sourceId: 786892,
        title: 'Movie',
      );

      final streams = await provider.resolve(movie);
      expect(streams.single.url, 'https://vixsrc.to/movie/786892/');
      expect(streams.single.isEmbed, isTrue);
    });

    test('builds a selected TV episode embed route', () async {
      const MediaModel episode = MediaModel(
        source: MetadataSource.tmdb,
        type: MediaType.series,
        sourceId: 1399,
        title: 'Series',
        seasonNumber: 1,
        episodeNumber: 5,
      );

      final streams = await provider.resolve(episode);
      expect(streams.single.url, 'https://vixsrc.to/tv/1399/1/5/');
    });

    test('does not invent Vixsrc identifiers for AniList-only anime', () {
      const MediaModel anime = MediaModel(
        source: MetadataSource.anilist,
        type: MediaType.anime,
        sourceId: 16498,
        title: 'Anime',
      );
      expect(provider.supports(anime), isFalse);
    });
  });


  group('Sowflix reference embed providers', () {
    const MediaModel movie = MediaModel(
      source: MetadataSource.tmdb,
      type: MediaType.movie,
      sourceId: 550,
      title: 'Movie',
    );
    const MediaModel episode = MediaModel(
      source: MetadataSource.tmdb,
      type: MediaType.series,
      sourceId: 1399,
      title: 'Series',
      seasonNumber: 2,
      episodeNumber: 5,
    );

    test('VidFast builds movie and TV episode embed URLs', () async {
      final VidFastSourceProvider provider = VidFastSourceProvider();
      expect((await provider.resolve(movie)).single.url,
          'https://vidfast.pro/movie/550?autoPlay=true');
      expect((await provider.resolve(episode)).single.url,
          'https://vidfast.pro/tv/1399/2/5?autoPlay=true');
      expect((await provider.resolve(movie)).single.isEmbed, isTrue);
    });

    test('VidLink builds movie and TV episode embed URLs', () async {
      final VidLinkSourceProvider provider = VidLinkSourceProvider();
      expect((await provider.resolve(movie)).single.url,
          'https://vidlink.pro/movie/550?autoplay=true');
      expect((await provider.resolve(episode)).single.url,
          'https://vidlink.pro/tv/1399/2/5?autoplay=true');
    });

    test('VidSrc builds TMDB query URLs for movies and episodes', () async {
      final VidSrcSourceProvider provider = VidSrcSourceProvider();
      expect((await provider.resolve(movie)).single.url,
          'https://vidsrc.sh/embed/movie?tmdb=550');
      expect((await provider.resolve(episode)).single.url,
          'https://vidsrc.sh/embed/tv?tmdb=1399&season=2&episode=5');
    });

    test('Sowflix embed providers do not invent TMDB ids for anime records', () {
      const MediaModel anime = MediaModel(
        source: MetadataSource.anilist,
        type: MediaType.anime,
        sourceId: 21,
        title: 'Anime',
      );
      expect(VidFastSourceProvider().supports(anime), isFalse);
      expect(VidLinkSourceProvider().supports(anime), isFalse);
      expect(VidSrcSourceProvider().supports(anime), isFalse);
    });
  });

  test('embed providers are instant and run before the search sources', () {
    expect(const VidFastSourceProvider().instant, isTrue);
    expect(const VidLinkSourceProvider().instant, isTrue);
    expect(const VidSrcSourceProvider().instant, isTrue);
    expect(const VidNestSourceProvider().instant, isTrue);
    expect(const VixsrcSourceProvider().instant, isTrue);
    expect(const VidFastSourceProvider().priority, lessThan(const VidLinkSourceProvider().priority));
    expect(const VidLinkSourceProvider().priority, lessThan(const VidSrcSourceProvider().priority));
  });
}
