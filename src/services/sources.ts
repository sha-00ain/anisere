import type { MediaModel } from '../types/media';
import type { SourceProviderDef, SourceStream, TrackOption } from '../types/models';

function episodeLabel(media: MediaModel): string {
  if (media.type === 'movie') return 'Movie';
  const s = String(media.seasonNumber ?? 1).padStart(2, '0');
  const e = String(media.episodeNumber ?? 1).padStart(2, '0');
  return `S${s}E${e}`;
}

const STANDARD_MOVIE_AUDIO: TrackOption[] = [
  { code: 'default', label: 'Original / Default' },
  { code: 'en', label: 'English' },
  { code: 'hi', label: 'Hindi' },
  { code: 'bn', label: 'Bengali' },
];

const STANDARD_SUBTITLES: TrackOption[] = [
  { code: 'off', label: 'Off' },
  { code: 'en', label: 'English' },
  { code: 'bn', label: 'Bengali' },
  { code: 'hi', label: 'Hindi' },
  { code: 'es', label: 'Spanish' },
  { code: 'fr', label: 'French' },
];

const ANIME_SUB_DUB_EN: TrackOption[] = [
  { code: 'sub', label: 'Japanese (Sub)', mode: 'sub' },
  { code: 'dub-en', label: 'English Dub', mode: 'dub' },
];

const ANIME_SUB_DUB_MULTI: TrackOption[] = [
  { code: 'sub', label: 'Japanese (Sub)', mode: 'sub' },
  { code: 'dub-en', label: 'English Dub', mode: 'dub' },
  { code: 'dub-hi', label: 'Hindi Dub', mode: 'dub' },
];

function appendParams(base: string, params: Record<string, string | undefined>): string {
  try {
    const u = new URL(base);
    for (const [k, v] of Object.entries(params)) {
      if (v && v !== 'off' && v !== 'default') u.searchParams.set(k, v);
    }
    return u.toString();
  } catch {
    return base;
  }
}

export const SOURCE_PROVIDERS: SourceProviderDef[] = [
  // -------------------- Movies & TV Series --------------------
  {
    id: 'vidlink',
    name: 'VidLink',
    priority: 10,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      const sub = opts?.subtitle;
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • VidLink`,
            url: appendParams(`https://vidlink.pro/anime/${m.sourceId}/${e}/sub`, {
              primaryColor: 'e5484d',
              autoplay: 'true',
              sub_lang: sub,
            }),
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • VidLink`,
            url: appendParams(`https://vidlink.pro/anime/${m.sourceId}/${e}/dub`, {
              primaryColor: 'e5484d',
              autoplay: 'true',
              sub_lang: sub,
            }),
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const path = m.type === 'movie' ? `/movie/${m.sourceId}` : `/tv/${m.sourceId}/${s}/${e}`;
      const audio = opts?.audio;
      return [
        {
          label: `${episodeLabel(m)} • VidLink`,
          url: appendParams(`https://vidlink.pro${path}`, {
            autoplay: 'true',
            primaryColor: 'e5484d',
            secondaryColor: '1c2330',
            lang: audio && audio !== 'default' ? audio : undefined,
            ds_lang: sub && sub !== 'off' ? sub : undefined,
          }),
          isEmbed: true,
          audio: audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidfast',
    name: 'VidFast',
    priority: 12,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const path = m.type === 'movie' ? `/movie/${m.sourceId}` : `/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidFast`,
          url: appendParams(`https://vidfast.pro${path}`, {
            autoPlay: 'true',
            theme: 'e5484d',
            sub: opts?.subtitle,
            lang: opts?.audio,
          }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'videasy',
    name: 'Videasy',
    priority: 14,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      const sub = opts?.subtitle;
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • Videasy`,
            url: appendParams(`https://player.videasy.net/anime/${m.sourceId}/${e}`, {
              color: 'e5484d',
              dub: 'false',
              lang: sub,
            }),
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • Videasy`,
            url: appendParams(`https://player.videasy.net/anime/${m.sourceId}/${e}`, {
              color: 'e5484d',
              dub: 'true',
              lang: sub,
            }),
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://player.videasy.net/movie/${m.sourceId}`
          : `https://player.videasy.net/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • Videasy`,
          url: appendParams(base, {
            color: 'e5484d',
            overlay: 'true',
            lang: opts?.audio,
            sub: opts?.subtitle,
          }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc-cc',
    name: 'VidSrc.cc',
    priority: 16,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      const sub = opts?.subtitle;
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • VidSrc.cc`,
            url: appendParams(`https://vidsrc.cc/v2/embed/anime/ani${m.sourceId}/${e}/sub`, {
              autoPlay: 'true',
              ds_lang: sub,
            }),
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • VidSrc.cc`,
            url: appendParams(`https://vidsrc.cc/v2/embed/anime/ani${m.sourceId}/${e}/dub`, {
              autoPlay: 'true',
              ds_lang: sub,
            }),
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://vidsrc.cc/v2/embed/movie/${m.sourceId}`
          : `https://vidsrc.cc/v2/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc.cc`,
          url: appendParams(base, {
            autoPlay: 'true',
            lang: opts?.audio,
            ds_lang: sub,
          }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidnest',
    name: 'VidNest',
    priority: 18,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      const e = m.episodeNumber ?? 1;
      if (m.source === 'anilist' && m.type === 'anime') {
        return [
          {
            label: `EP ${e} • Sub • VidNest`,
            url: `https://vidnest.fun/anime/${m.sourceId}/${e}/sub`,
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_MULTI,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • VidNest`,
            url: `https://vidnest.fun/anime/${m.sourceId}/${e}/dub`,
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_MULTI,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • Hindi Dub • VidNest`,
            url: `https://vidnest.fun/anime/${m.sourceId}/${e}/hindi`,
            isEmbed: true,
            audio: 'dub-hi',
            audioLabel: 'Hindi Dub',
            audioOptions: ANIME_SUB_DUB_MULTI,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const path = m.type === 'movie' ? `/movie/${m.sourceId}` : `/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidNest`,
          url: appendParams(`https://vidnest.fun${path}`, {
            lang: opts?.audio,
            sub: opts?.subtitle,
          }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc',
    name: 'VidSrc',
    priority: 20,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://vidsrc.xyz/embed/movie/${m.sourceId}`
          : `https://vidsrc.xyz/embed/tv/${m.sourceId}/${s}-${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc`,
          url: appendParams(base, { ds_lang: opts?.subtitle }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc-to',
    name: 'VidSrc.to',
    priority: 22,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://vidsrc.to/embed/movie/${m.sourceId}`
          : `https://vidsrc.to/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc.to`,
          url: appendParams(base, { ds_lang: opts?.subtitle }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'autoembed',
    name: 'AutoEmbed',
    priority: 24,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://player.autoembed.cc/embed/movie/${m.sourceId}`
          : `https://player.autoembed.cc/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • AutoEmbed`,
          url: appendParams(base, {
            server: opts?.audio === 'hi' ? '3' : undefined,
            sub: opts?.subtitle,
          }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'embed-su',
    name: 'Embed.su',
    priority: 26,
    instant: true,
    sandboxSafe: false,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://embed.su/embed/movie/${m.sourceId}`
          : `https://embed.su/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • Embed.su`,
          url: appendParams(base, { ds_lang: opts?.subtitle }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: '2embed',
    name: '2Embed',
    priority: 28,
    instant: true,
    sandboxSafe: false,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
      { code: 'hi', label: 'Hindi' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const base =
        m.type === 'movie'
          ? `https://www.2embed.cc/embed/${m.sourceId}`
          : `https://www.2embed.cc/embedtv/${m.sourceId}&s=${s}&e=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • 2Embed`,
          url: base,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
            { code: 'hi', label: 'Hindi' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'moviesapi',
    name: 'MoviesAPI',
    priority: 30,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://moviesapi.club/movie/${m.sourceId}`
          : `https://moviesapi.club/tv/${m.sourceId}-${s}-${e}`;
      return [
        {
          label: `${episodeLabel(m)} • MoviesAPI`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vixsrc',
    name: 'Vixsrc',
    priority: 34,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
      { code: 'it', label: 'Italian' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const path = m.type === 'movie' ? `/movie/${m.sourceId}/` : `/tv/${m.sourceId}/${s}/${e}/`;
      return [
        {
          label: `${episodeLabel(m)} • Vixsrc`,
          url: appendParams(`https://vixsrc.to${path}`, { lang: opts?.audio }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
            { code: 'it', label: 'Italian' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc-icu',
    name: 'VidSrc.icu',
    priority: 15,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • VidSrc.icu`,
            url: `https://vidsrc.icu/embed/anime/${m.sourceId}/${e}/0`,
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • VidSrc.icu`,
            url: `https://vidsrc.icu/embed/anime/${m.sourceId}/${e}/1`,
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://vidsrc.icu/embed/movie/${m.sourceId}`
          : `https://vidsrc.icu/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc.icu`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'megaplay',
    name: 'MegaPlay',
    priority: 17,
    instant: true,
    sandboxSafe: true,
    supportsAudio: ANIME_SUB_DUB_EN,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.type === 'anime' && Boolean(m.malId || m.source === 'jikan'),
    resolve: (m): SourceStream[] => {
      const malId = m.malId || m.sourceId;
      const e = m.episodeNumber ?? 1;
      return [
        {
          label: `EP ${e} • Sub • MegaPlay`,
          url: `https://megaplay.buzz/stream/s-2/${malId}/${e}/sub`,
          isEmbed: true,
          audio: 'sub',
          audioLabel: 'Japanese (Sub)',
          audioOptions: ANIME_SUB_DUB_EN,
          subtitleOptions: STANDARD_SUBTITLES,
        },
        {
          label: `EP ${e} • English Dub • MegaPlay`,
          url: `https://megaplay.buzz/stream/s-2/${malId}/${e}/dub`,
          isEmbed: true,
          audio: 'dub-en',
          audioLabel: 'English Dub',
          audioOptions: ANIME_SUB_DUB_EN,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'bingeapi',
    name: 'BingeAPI',
    priority: 19,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://bingeapi.st/embed/movie/${m.sourceId}`
          : `https://bingeapi.st/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • BingeAPI`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'embedwave',
    name: 'EmbedWave',
    priority: 21,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://embedwave.cc/embed/movie/${m.sourceId}`
          : `https://embedwave.cc/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • EmbedWave`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'rivestream',
    name: 'RiveStream',
    priority: 23,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • RiveStream`,
            url: `https://rivestream.org/embed?type=anime&id=${m.sourceId}&episode=${e}&lang=sub`,
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • RiveStream`,
            url: `https://rivestream.org/embed?type=anime&id=${m.sourceId}&episode=${e}&lang=dub`,
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://rivestream.org/embed?type=movie&id=${m.sourceId}`
          : `https://rivestream.org/embed?type=tv&id=${m.sourceId}&season=${s}&episode=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • RiveStream`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'multiembed',
    name: 'MultiEmbed',
    priority: 25,
    instant: true,
    sandboxSafe: false,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://multiembed.mov/?video_id=${m.sourceId}&tmdb=1`
          : `https://multiembed.mov/?video_id=${m.sourceId}&tmdb=1&s=${s}&e=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • MultiEmbed`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'videasy-org',
    name: 'Videasy Alt',
    priority: 31,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://videasy.org/embed/movie/${m.sourceId}`
          : `https://videasy.org/embed/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • Videasy Alt`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc-sh',
    name: 'VidSrc.sh',
    priority: 33,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://vidsrc.sh/embed/movie?tmdb=${m.sourceId}`
          : `https://vidsrc.sh/embed/tv?tmdb=${m.sourceId}&season=${s}&episode=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc.sh`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidcore',
    name: 'VidCore',
    priority: 13,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://vidcore.net/movie/${m.sourceId}`
          : `https://vidcore.net/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidCore`,
          url: appendParams(url, { autoPlay: 'true', theme: 'e5484d', lang: opts?.audio }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'rivestream-app',
    name: 'RiveStream.app',
    priority: 24,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) =>
      (m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series')) ||
      (m.source === 'anilist' && m.type === 'anime'),
    resolve: (m, opts): SourceStream[] => {
      if (m.source === 'anilist' && m.type === 'anime') {
        const e = m.episodeNumber ?? 1;
        return [
          {
            label: `EP ${e} • Sub • RiveStream.app`,
            url: `https://www.rivestream.app/embed?type=anime&id=${m.sourceId}&episode=${e}&lang=sub`,
            isEmbed: true,
            audio: 'sub',
            audioLabel: 'Japanese (Sub)',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
          {
            label: `EP ${e} • English Dub • RiveStream.app`,
            url: `https://www.rivestream.app/embed?type=anime&id=${m.sourceId}&episode=${e}&lang=dub`,
            isEmbed: true,
            audio: 'dub-en',
            audioLabel: 'English Dub',
            audioOptions: ANIME_SUB_DUB_EN,
            subtitleOptions: STANDARD_SUBTITLES,
          },
        ];
      }
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://www.rivestream.app/embed?type=movie&id=${m.sourceId}`
          : `https://www.rivestream.app/embed?type=tv&id=${m.sourceId}&season=${s}&episode=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • RiveStream.app`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'vidsrc-me',
    name: 'VidSrc.me',
    priority: 27,
    instant: true,
    sandboxSafe: true,
    supportsAudio: [
      { code: 'default', label: 'Original / Default' },
      { code: 'en', label: 'English' },
    ],
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://vidsrc.me/embed/movie?tmdb=${m.sourceId}`
          : `https://vidsrc.me/embed/tv?tmdb=${m.sourceId}&season=${s}&episode=${e}`;
      return [
        {
          label: `${episodeLabel(m)} • VidSrc.me`,
          url: appendParams(url, { ds_lang: opts?.subtitle }),
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: [
            { code: 'default', label: 'Original / Default' },
            { code: 'en', label: 'English' },
          ],
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'autoembed-co',
    name: 'AutoEmbed.co',
    priority: 29,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://autoembed.co/movie/tmdb/${m.sourceId}`
          : `https://autoembed.co/tv/tmdb/${m.sourceId}-${s}-${e}`;
      return [
        {
          label: `${episodeLabel(m)} • AutoEmbed.co`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'hexa',
    name: 'Hexa.su',
    priority: 32,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://hexa.su/watch/movie/${m.sourceId}`
          : `https://hexa.su/watch/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • Hexa.su`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'flixer',
    name: 'Flixer.su',
    priority: 35,
    instant: true,
    sandboxSafe: true,
    supportsAudio: STANDARD_MOVIE_AUDIO,
    supportsSubtitles: STANDARD_SUBTITLES,
    supports: (m) => m.source === 'tmdb' && (m.type === 'movie' || m.type === 'series'),
    resolve: (m, opts) => {
      const s = m.seasonNumber ?? 1;
      const e = m.episodeNumber ?? 1;
      const url =
        m.type === 'movie'
          ? `https://flixer.su/watch/movie/${m.sourceId}`
          : `https://flixer.su/watch/tv/${m.sourceId}/${s}/${e}`;
      return [
        {
          label: `${episodeLabel(m)} • Flixer.su`,
          url,
          isEmbed: true,
          audio: opts?.audio ?? 'default',
          audioOptions: STANDARD_MOVIE_AUDIO,
          subtitleOptions: STANDARD_SUBTITLES,
        },
      ];
    },
  },
  {
    id: 'hindilinks4u',
    name: 'Hindi • Server 3',
    priority: 60,
    instant: false,
    manualOnly: true,
    supports: (m) => m.type === 'movie' || m.type === 'series',
    resolve: (m) => [
      {
        label: `Search HindiLinks4u • ${m.title}`,
        url: `https://hindilinks4u.chat/?s=${encodeURIComponent(m.title)}`,
        isEmbed: true,
      },
    ],
  },
];

export function getProvidersForMedia(media: MediaModel): SourceProviderDef[] {
  return SOURCE_PROVIDERS.filter((p) => p.supports(media)).sort((a, b) => a.priority - b.priority);
}
