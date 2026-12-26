import type {
  AnimeEpisodeInfo,
  MediaModel,
  MediaRef,
  MediaRelation,
  MediaRelationKind,
  MediaType,
  TmdbEpisode,
  TmdbSeason,
} from '../types/media';
import type {
  BdixDirEntry,
  BdixMatch,
  BdixServer,
  BestFreeStreamingDirectory,
  BestFreeStreamingSite,
  ExtractedStream,
  ScrapeResponse,
  TorrentLiveInfo,
  TorrentSearchResult,
} from '../types/models';
import {
  apiUrl,
  getEmbeddedTmdbKey,
  isBackendAvailable,
  markBackendOffline,
  markBackendOnline,
  parseJsonSafely,
  resolveProxyUrl,
} from './apiBase';
import {
  nativeBdixBrowse,
  nativeBdixSearch,
  nativeBestFreeStreamingDirectory,
  nativeExtractBatch,
  nativeExtractSite,
  nativeTorrentSearch,
  nativeUnwrapUrl,
} from './nativeEngines';

const TMDB_POSTER_BASE = 'https://image.tmdb.org/t/p/w342';
const TMDB_BACKDROP_BASE = 'https://image.tmdb.org/t/p/w780';

export class MissingApiKeyError extends Error {
  constructor(service: string) {
<<<<<<< HEAD
    super(`${service} API key is not configured for this build.`);
=======
    super(
      `${service} API key is not configured on the server. Set TMDB_API_KEY in .env to enable movies and TMDB dramas.`
    );
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
    this.name = 'MissingApiKeyError';
  }
}

// ---------------------------------------------------------------------------
// Fast in-memory TTL cache + in-flight request deduplication (reduces lag)
// ---------------------------------------------------------------------------
interface CacheEntry {
  expiresAt: number;
  value: unknown;
}

const MEMORY_CACHE = new Map<string, CacheEntry>();
const IN_FLIGHT = new Map<string, Promise<unknown>>();
const MAX_CACHE_ENTRIES = 120;

function withCache<T>(key: string, fetcher: () => Promise<T>, ttlMs = 5 * 60 * 1000): Promise<T> {
  const now = Date.now();
  const hit = MEMORY_CACHE.get(key);
  if (hit && hit.expiresAt > now) {
    return Promise.resolve(hit.value as T);
  }
  const existing = IN_FLIGHT.get(key);
  if (existing) {
    return existing as Promise<T>;
  }
  const promise = fetcher()
    .then((result) => {
      if (MEMORY_CACHE.size >= MAX_CACHE_ENTRIES) {
        const oldest = MEMORY_CACHE.keys().next().value;
        if (oldest) MEMORY_CACHE.delete(oldest);
      }
      MEMORY_CACHE.set(key, { expiresAt: Date.now() + ttlMs, value: result });
      return result;
    })
    .finally(() => {
      IN_FLIGHT.delete(key);
    });
  IN_FLIGHT.set(key, promise);
  return promise;
}

export function clearApiCache(): void {
  MEMORY_CACHE.clear();
}

function stripHtml(input?: string | null): string {
  if (!input) return '';
  return input
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<[^>]*>/g, '')
    .trim();
}

function prettyStatus(raw?: string | null): string | undefined {
  if (!raw) return undefined;
  const lower = raw.toLowerCase().replace(/_/g, ' ');
  return lower.charAt(0).toUpperCase() + lower.slice(1);
}

function prettyRelation(raw: string): string {
  const map: Record<string, string> = {
    PREQUEL: 'Prequel',
    SEQUEL: 'Sequel',
    PARENT: 'Main Series',
    SIDE_STORY: 'Side Story',
    SPIN_OFF: 'Spin-off',
    ALTERNATIVE: 'Alternative',
    SUMMARY: 'Summary',
    COMPILATION: 'Compilation',
    CHARACTER: 'Special',
    OTHER: 'Special',
    ADAPTATION: 'Adaptation',
  };
  return map[raw] || raw.replace(/_/g, ' ');
}

function classifyRelation(relationType: string, format?: string): MediaRelationKind | null {
  if (relationType === 'PREQUEL' || relationType === 'SEQUEL' || relationType === 'PARENT') {
    if (format === 'OVA' || format === 'SPECIAL' || format === 'ONA') return 'special';
    return 'season';
  }
  if (
    relationType === 'SIDE_STORY' ||
    relationType === 'SPIN_OFF' ||
    relationType === 'ALTERNATIVE'
  ) {
    return 'spinoff';
  }
  if (
    relationType === 'SUMMARY' ||
    relationType === 'COMPILATION' ||
    relationType === 'CHARACTER' ||
    relationType === 'OTHER' ||
    format === 'SPECIAL' ||
    format === 'OVA' ||
    format === 'MOVIE'
  ) {
    return 'special';
  }
  return null;
}

function firstNonEmpty(values: Array<unknown>): string | undefined {
  for (const v of values) {
    if (typeof v === 'string' && v.trim()) return v.trim();
  }
  return undefined;
}

function parseTmdb(json: Record<string, unknown>, type: MediaType): MediaModel {
  const isMovie = type === 'movie';
  const title = String((isMovie ? json.title : json.name) ?? 'Untitled');
  const originalTitle = (isMovie ? json.original_title : json.original_name) as string | undefined;
  const date = (isMovie ? json.release_date : json.first_air_date) as string | undefined;
  const year =
    date && date.length >= 4 ? Number.parseInt(date.slice(0, 4), 10) || undefined : undefined;
  const genresRaw = Array.isArray(json.genres) ? json.genres : [];
  const genres = genresRaw
    .map((g) => (g && typeof g === 'object' ? String((g as { name?: unknown }).name ?? '') : ''))
    .filter(Boolean);
  const poster =
    typeof json.poster_path === 'string' ? `${TMDB_POSTER_BASE}${json.poster_path}` : undefined;
  const backdrop =
    typeof json.backdrop_path === 'string'
      ? `${TMDB_BACKDROP_BASE}${json.backdrop_path}`
      : undefined;

  return {
    source: 'tmdb',
    type,
    sourceId: Number(json.id ?? 0),
    title,
    originalTitle,
    altTitles: originalTitle && originalTitle !== title ? [originalTitle] : [],
    overview: typeof json.overview === 'string' ? json.overview : '',
    posterUrl: poster,
    backdropUrl: backdrop,
    rating: typeof json.vote_average === 'number' ? json.vote_average : 0,
    genres,
    year,
    episodeCount: typeof json.number_of_episodes === 'number' ? json.number_of_episodes : undefined,
    status: typeof json.status === 'string' ? json.status : undefined,
  };
}

function parseAniList(json: Record<string, unknown>): MediaModel {
  const titles = (json.title as Record<string, unknown> | undefined) ?? {};
  const title = firstNonEmpty([titles.english, titles.romaji, titles.native]) ?? 'Untitled';
  const cover = (json.coverImage as Record<string, unknown> | undefined) ?? {};
  const start = (json.startDate as Record<string, unknown> | undefined) ?? {};
  const year =
    (typeof json.seasonYear === 'number' ? json.seasonYear : undefined) ??
    (typeof start.year === 'number' ? start.year : undefined);
  const genres = Array.isArray(json.genres) ? json.genres.map(String) : [];
  const altSet = new Set<string>();
  for (const name of [titles.english, titles.romaji, titles.native]) {
    if (typeof name === 'string' && name.trim() && name !== title) altSet.add(name);
  }

  let relations: MediaRelation[] | undefined;
  const relObj = json.relations as
    | { edges?: Array<{ relationType?: string; node?: Record<string, unknown> }> }
    | undefined;
  if (relObj && Array.isArray(relObj.edges)) {
    const parsedRels: MediaRelation[] = [];
    for (const edge of relObj.edges) {
      const node = edge.node;
      if (!node || node.type !== 'ANIME') continue;
      const relType = String(edge.relationType || '');
      const fmt = typeof node.format === 'string' ? node.format : undefined;
      const kind = classifyRelation(relType, fmt);
      if (!kind) continue;
      parsedRels.push({
        kind,
        relationType: relType,
        label:
          fmt && (fmt === 'MOVIE' || fmt === 'OVA' || fmt === 'SPECIAL' || fmt === 'ONA')
            ? `${prettyRelation(relType)} · ${fmt}`
            : prettyRelation(relType),
        media: parseAniList(node),
      });
    }
    relations = parsedRels;
  }

  return {
    source: 'anilist',
    type: 'anime',
    sourceId: Number(json.id ?? 0),
    malId: typeof json.idMal === 'number' ? json.idMal : undefined,
    title,
    originalTitle: typeof titles.native === 'string' ? titles.native : undefined,
    altTitles: Array.from(altSet),
    overview: stripHtml(json.description as string | undefined),
    posterUrl: (cover.large as string | undefined) || (cover.extraLarge as string | undefined),
    backdropUrl: typeof json.bannerImage === 'string' ? json.bannerImage : undefined,
    rating: typeof json.averageScore === 'number' ? json.averageScore / 10 : 0,
    genres,
    year,
    episodeCount: typeof json.episodes === 'number' ? json.episodes : undefined,
    status: prettyStatus(json.status as string | undefined),
    format: typeof json.format === 'string' ? json.format : undefined,
    relations,
  };
}

function parseJikan(json: Record<string, unknown>): MediaModel {
  const title = firstNonEmpty([json.title_english, json.title, json.title_japanese]) ?? 'Untitled';
  const images = (json.images as Record<string, Record<string, string>> | undefined) ?? {};
  const genresRaw = Array.isArray(json.genres) ? json.genres : [];
  const aired = (json.aired as { prop?: { from?: { year?: number } } } | undefined) ?? {};
  const altSet = new Set<string>();
  for (const name of [json.title_english, json.title, json.title_japanese]) {
    if (typeof name === 'string' && name.trim() && name !== title) altSet.add(name);
  }
  return {
    source: 'jikan',
    type: 'anime',
    sourceId: Number(json.mal_id ?? 0),
    malId: Number(json.mal_id ?? 0) || undefined,
    title,
    originalTitle: typeof json.title_japanese === 'string' ? json.title_japanese : undefined,
    altTitles: Array.from(altSet),
    overview: typeof json.synopsis === 'string' ? json.synopsis : '',
    posterUrl: images.jpg?.large_image_url || images.jpg?.image_url,
    rating: typeof json.score === 'number' ? json.score : 0,
    genres: genresRaw
      .map((g) => (g && typeof g === 'object' ? String((g as { name?: unknown }).name ?? '') : ''))
      .filter(Boolean),
    year: (typeof json.year === 'number' ? json.year : undefined) ?? aired.prop?.from?.year,
    episodeCount: typeof json.episodes === 'number' ? json.episodes : undefined,
    status: typeof json.status === 'string' ? json.status : undefined,
    format: typeof json.type === 'string' ? json.type : undefined,
  };
}

function parseKitsu(item: Record<string, unknown>): MediaModel {
  const attr = (item.attributes as Record<string, unknown> | undefined) ?? {};
  const titles = (attr.titles as Record<string, unknown> | undefined) ?? {};
  const title =
    firstNonEmpty([titles.en, titles.en_jp, attr.canonicalTitle, titles.ja_jp]) ?? 'Untitled';
  const start = typeof attr.startDate === 'string' ? attr.startDate : undefined;
  const posterObj = (attr.posterImage as Record<string, string> | undefined) ?? {};
  const coverObj = (attr.coverImage as Record<string, string> | undefined) ?? {};
  const ratingNum = Number.parseFloat(String(attr.averageRating ?? ''));
  return {
    source: 'kitsu',
    type: 'anime',
    sourceId: Number.parseInt(String(item.id ?? '0'), 10) || 0,
    title,
    originalTitle: typeof titles.ja_jp === 'string' ? titles.ja_jp : undefined,
    altTitles: [titles.en, titles.en_jp, attr.canonicalTitle, titles.ja_jp].filter(
      (v): v is string => typeof v === 'string' && v.trim().length > 0 && v !== title
    ),
    overview: typeof attr.synopsis === 'string' ? attr.synopsis : '',
    posterUrl: posterObj.large || posterObj.original,
    backdropUrl: coverObj.large || coverObj.original,
    rating: Number.isFinite(ratingNum) ? ratingNum / 10 : 0,
    genres: [],
    year:
      start && start.length >= 4 ? Number.parseInt(start.slice(0, 4), 10) || undefined : undefined,
    episodeCount: typeof attr.episodeCount === 'number' ? attr.episodeCount : undefined,
    status: prettyStatus(attr.status as string | undefined),
    format: typeof attr.subtype === 'string' ? attr.subtype.toUpperCase() : undefined,
  };
}

function parseTvmaze(json: Record<string, unknown>): MediaModel {
  const image = (json.image as Record<string, string> | undefined) ?? {};
  const ratingObj = (json.rating as { average?: number } | undefined) ?? {};
  const premiered = typeof json.premiered === 'string' ? json.premiered : undefined;
  return {
    source: 'tvmaze',
    type: 'series',
    sourceId: Number(json.id ?? 0),
    title: typeof json.name === 'string' ? json.name : 'Untitled',
    altTitles: [],
    overview: stripHtml(json.summary as string | undefined),
    posterUrl: image.medium || image.original,
    backdropUrl: image.original,
    rating: typeof ratingObj.average === 'number' ? ratingObj.average : 0,
    genres: Array.isArray(json.genres) ? json.genres.map(String) : [],
    year:
      premiered && premiered.length >= 4
        ? Number.parseInt(premiered.slice(0, 4), 10) || undefined
        : undefined,
    status: typeof json.status === 'string' ? json.status : undefined,
  };
}

const ANILIST_FIELDS = `
id
idMal
title { romaji english native }
description(asHtml: false)
coverImage { large extraLarge }
bannerImage
averageScore
genres
episodes
status
format
seasonYear
startDate { year }
`;

const ANILIST_RELATIONS = `
relations {
  edges {
    relationType(version: 2)
    node {
      id
      idMal
      type
      format
      title { romaji english native }
      coverImage { large extraLarge }
      bannerImage
      averageScore
      episodes
      status
      seasonYear
      startDate { year }
      genres
    }
  }
}
`;

function directUpstreamUrl(apiPath: string): string | null {
  if (apiPath.startsWith('/api/jikan/')) {
    return `https://api.jikan.moe/v4/${apiPath.slice('/api/jikan/'.length)}`;
  }
  if (apiPath.startsWith('/api/kitsu/')) {
    return `https://kitsu.io/api/edge/${apiPath.slice('/api/kitsu/'.length)}`;
  }
  if (apiPath.startsWith('/api/tvmaze/')) {
    return `https://api.tvmaze.com/${apiPath.slice('/api/tvmaze/'.length)}`;
  }
  if (apiPath.startsWith('/api/tmdb/')) {
    const key = getEmbeddedTmdbKey();
    if (!key) return null;
    const rawSub = apiPath.slice('/api/tmdb/'.length);
    const [subPath, qs] = rawSub.split('?');
    const target = new URL(`https://api.themoviedb.org/3/${subPath}`);
    if (qs) {
      new URLSearchParams(qs).forEach((v, k) => {
        if (k !== 'api_key') target.searchParams.set(k, v);
      });
    }
    target.searchParams.set('api_key', key);
    if (!target.searchParams.has('language')) target.searchParams.set('language', 'en-US');
    if (!target.searchParams.has('include_adult')) target.searchParams.set('include_adult', 'false');
    return target.toString();
  }
  return null;
}

async function postAniList(query: string, variables: Record<string, unknown>) {
  const tryEndpoint = async (endpoint: string) => {
    const res = await fetch(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ query, variables }),
    });
    if (!res.ok) {
      throw new Error(`AniList HTTP ${res.status}`);
    }
    const parsed = await parseJsonSafely<{
      data?: { Page?: { media?: Record<string, unknown>[] }; Media?: Record<string, unknown> };
      errors?: Array<{ message?: string }>;
    }>(res);
    if (!parsed.ok) {
      throw new Error(parsed.isHtml ? '__HTML_FALLBACK__' : 'Invalid AniList response');
    }
    if (!parsed.data.data) {
      throw new Error(parsed.data.errors?.[0]?.message || 'Unexpected AniList response');
    }
    return parsed.data.data;
  };

  if (isBackendAvailable()) {
    try {
      const data = await tryEndpoint(apiUrl('/api/anilist'));
      markBackendOnline();
      return data;
    } catch (err) {
      const msg = err instanceof Error ? err.message : '';
      if (msg === '__HTML_FALLBACK__') {
        markBackendOffline();
      }
      // Fall through to direct public AniList GraphQL endpoint
    }
  }
  return tryEndpoint('https://graphql.anilist.co');
}

async function fetchJsonDirect<T>(url: string): Promise<T> {
  const res = await fetch(url, { headers: { Accept: 'application/json' } });
  if (!res.ok) {
    throw new Error(`Request failed (${res.status})`);
  }
  const parsed = await parseJsonSafely<T>(res);
  if (!parsed.ok) {
    throw new Error('Server returned an unexpected response.');
  }
  return parsed.data;
}

async function fetchJson<T>(url: string): Promise<T> {
  const direct = directUpstreamUrl(url);

  if (isBackendAvailable()) {
    try {
      const res = await fetch(apiUrl(url));
      const parsed = await parseJsonSafely<T & { code?: string; error?: string }>(res);
      if (parsed.ok) {
        markBackendOnline();
        if (!res.ok) {
          if (parsed.data?.code === 'MISSING_API_KEY') {
            throw new MissingApiKeyError('TMDB');
          }
          throw new Error(parsed.data?.error || `Request failed (${res.status})`);
        }
        return parsed.data;
      }
      if (parsed.isHtml) {
        markBackendOffline();
        if (direct) {
          return fetchJsonDirect<T>(direct);
        }
        if (url.startsWith('/api/tmdb/')) {
          throw new MissingApiKeyError('TMDB');
        }
        throw new Error('Could not reach upstream data source.');
      }
      if (!res.ok) {
        throw new Error(`Request failed (${res.status})`);
      }
      throw new Error('Unexpected response received.');
    } catch (err) {
      if (err instanceof MissingApiKeyError) throw err;
      if (direct) {
        return fetchJsonDirect<T>(direct);
      }
      throw err;
    }
  }

  if (direct) {
    return fetchJsonDirect<T>(direct);
  }
  if (url.startsWith('/api/tmdb/')) {
    throw new MissingApiKeyError('TMDB');
  }
  throw new Error('Could not reach upstream data source.');
}

async function firstSuccess<T>(attempts: Array<() => Promise<T>>): Promise<T> {
  let firstErr: unknown;
  for (const fn of attempts) {
    try {
      return await fn();
    } catch (err) {
      if (firstErr === undefined) firstErr = err;
    }
  }
  throw firstErr instanceof Error ? firstErr : new Error('All sources failed');
}

function currentAnimeSeason(month: number): string {
  if (month >= 1 && month <= 3) return 'WINTER';
  if (month >= 4 && month <= 6) return 'SPRING';
  if (month >= 7 && month <= 9) return 'SUMMER';
  return 'FALL';
}

export async function fetchServerConfig(): Promise<{
  appVersion: string;
  tmdbConfigured: boolean;
  backendAvailable: boolean;
}> {
  const embeddedTmdb = Boolean(getEmbeddedTmdbKey());
  if (!isBackendAvailable()) {
    return { appVersion: '0.7.0+8', tmdbConfigured: embeddedTmdb, backendAvailable: false };
  }
  try {
    const res = await fetch(apiUrl('/api/config'), { headers: { Accept: 'application/json' } });
    if (!res.ok) {
      markBackendOffline();
      return { appVersion: '0.7.0+8', tmdbConfigured: embeddedTmdb, backendAvailable: false };
    }
    const parsed = await parseJsonSafely<{ appVersion: string; tmdbConfigured: boolean }>(res);
    if (!parsed.ok || typeof parsed.data?.appVersion !== 'string') {
      markBackendOffline();
      return { appVersion: '0.7.0+8', tmdbConfigured: embeddedTmdb, backendAvailable: false };
    }
    markBackendOnline();
    return {
      appVersion: parsed.data.appVersion,
      tmdbConfigured: Boolean(parsed.data.tmdbConfigured) || embeddedTmdb,
      backendAvailable: true,
    };
  } catch {
    markBackendOffline();
    return { appVersion: '0.7.0+8', tmdbConfigured: embeddedTmdb, backendAvailable: false };
  }
}

export const MediaApi = {
  trendingAnime: () =>
    withCache('trendingAnime', () =>
      firstSuccess<MediaModel[]>([
        async () => {
          const data = await postAniList(
            `query ($perPage: Int) { Page(page: 1, perPage: $perPage) { media(type: ANIME, sort: TRENDING_DESC, isAdult: false) { ${ANILIST_FIELDS} } } }`,
            { perPage: 20 }
          );
          return (data.Page?.media ?? []).map(parseAniList);
        },
        async () => {
          const json = await fetchJson<{ data?: Record<string, unknown>[] }>(
            '/api/jikan/top/anime?filter=airing&limit=20&sfw=true'
          );
          return (json.data ?? []).map(parseJikan);
        },
        async () => {
          const json = await fetchJson<{ data?: Record<string, unknown>[] }>(
            '/api/kitsu/trending/anime?limit=20'
          );
          return (json.data ?? []).map(parseKitsu);
        },
      ])
    ),

  popularAnime: () =>
    withCache('popularAnime', () =>
      firstSuccess<MediaModel[]>([
        async () => {
          const data = await postAniList(
            `query ($perPage: Int) { Page(page: 1, perPage: $perPage) { media(type: ANIME, sort: POPULARITY_DESC, isAdult: false) { ${ANILIST_FIELDS} } } }`,
            { perPage: 20 }
          );
          return (data.Page?.media ?? []).map(parseAniList);
        },
        async () => {
          const json = await fetchJson<{ data?: Record<string, unknown>[] }>(
            '/api/jikan/top/anime?limit=20&sfw=true'
          );
          return (json.data ?? []).map(parseJikan);
        },
      ])
    ),

  seasonalAnime: () => {
    const now = new Date();
    const season = currentAnimeSeason(now.getMonth() + 1);
    const year = now.getFullYear();
    return withCache(`seasonalAnime:${season}:${year}`, async () => {
      const data = await postAniList(
        `query ($season: MediaSeason, $seasonYear: Int, $perPage: Int) { Page(page: 1, perPage: $perPage) { media(type: ANIME, season: $season, seasonYear: $seasonYear, sort: POPULARITY_DESC, isAdult: false) { ${ANILIST_FIELDS} } } }`,
        { season, seasonYear: year, perPage: 20 }
      );
      return (data.Page?.media ?? []).map(parseAniList);
    });
  },

  upcomingAnime: () =>
    withCache('upcomingAnime', async () => {
      const data = await postAniList(
        `query ($perPage: Int) { Page(page: 1, perPage: $perPage) { media(type: ANIME, status: NOT_YET_RELEASED, sort: POPULARITY_DESC, isAdult: false) { ${ANILIST_FIELDS} } } }`,
        { perPage: 20 }
      );
      return (data.Page?.media ?? []).map(parseAniList);
    }),

  trendingMovies: () =>
    withCache('trendingMovies', async () => {
      const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
        '/api/tmdb/trending/movie/week'
      );
      return (json.results ?? []).map((r) => parseTmdb(r, 'movie'));
    }),

  popularMovies: () =>
    withCache('popularMovies', async () => {
      const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
        '/api/tmdb/movie/popular'
      );
      return (json.results ?? []).map((r) => parseTmdb(r, 'movie'));
    }),

  topRatedMovies: () =>
    withCache('topRatedMovies', async () => {
      const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
        '/api/tmdb/movie/top_rated'
      );
      return (json.results ?? []).map((r) => parseTmdb(r, 'movie'));
    }),

  popularSeries: () =>
    withCache('popularSeries', () =>
      firstSuccess<MediaModel[]>([
        async () => {
          const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
            '/api/tmdb/tv/popular'
          );
          return (json.results ?? []).map((r) => parseTmdb(r, 'series'));
        },
        async () => {
          const list = await fetchJson<Record<string, unknown>[]>('/api/tvmaze/shows?page=0');
          return list
            .slice()
            .sort((a, b) => Number(b.weight ?? 0) - Number(a.weight ?? 0))
            .slice(0, 20)
            .map(parseTvmaze);
        },
      ])
    ),

  topRatedSeries: () =>
    withCache('topRatedSeries', async () => {
      const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
        '/api/tmdb/tv/top_rated'
      );
      return (json.results ?? []).map((r) => parseTmdb(r, 'series'));
    }),

  discoverDrama: (country?: string) => {
    const origin = country || 'KR|CN|JP|TH|TR|PK|IN';
    return withCache(`drama:${origin}`, async () => {
      const json = await fetchJson<{ results?: Record<string, unknown>[] }>(
        `/api/tmdb/discover/tv?sort_by=popularity.desc&with_origin_country=${encodeURIComponent(origin)}&with_genres=18`
      );
      return (json.results ?? []).map((r) => parseTmdb(r, 'series'));
    });
  },

  tmdbSeasons: (tvId: number): Promise<TmdbSeason[]> =>
    withCache(`tmdbSeasons:${tvId}`, async () => {
      const json = await fetchJson<{ seasons?: Record<string, unknown>[] }>(`/api/tmdb/tv/${tvId}`);
      return (json.seasons ?? []).map((s) => ({
        id: Number(s.id ?? 0),
        name: String(s.name ?? 'Season'),
        seasonNumber: Number(s.season_number ?? 0),
        episodeCount: Number(s.episode_count ?? 0),
      }));
    }),

  tmdbEpisodes: (tvId: number, seasonNumber: number): Promise<TmdbEpisode[]> =>
    withCache(`tmdbEpisodes:${tvId}:${seasonNumber}`, async () => {
      const json = await fetchJson<{ episodes?: Record<string, unknown>[] }>(
        `/api/tmdb/tv/${tvId}/season/${seasonNumber}`
      );
      return (json.episodes ?? []).map((ep) => ({
        id: Number(ep.id ?? 0),
        name: String(ep.name ?? 'Episode'),
        episodeNumber: Number(ep.episode_number ?? 0),
        overview: String(ep.overview ?? ''),
        stillUrl:
          typeof ep.still_path === 'string'
            ? `https://image.tmdb.org/t/p/w300${ep.still_path}`
            : undefined,
      }));
    }),

  animeEpisodes: (malId: number): Promise<AnimeEpisodeInfo[]> =>
    withCache(
      `animeEpisodes:${malId}`,
      async () => {
        const json = await fetchJson<{
          data?: Array<{ mal_id?: number; title?: string; filler?: boolean }>;
        }>(`/api/jikan/anime/${malId}/episodes`);
        return (json.data ?? []).map((ep, idx) => ({
          number: ep.mal_id ?? idx + 1,
          title: ep.title || `Episode ${idx + 1}`,
          filler: Boolean(ep.filler),
        }));
      },
      10 * 60 * 1000
    ),

  search: (type: MediaType, query: string): Promise<MediaModel[]> => {
    const encoded = encodeURIComponent(query);
    return withCache(
      `search:${type}:${query.toLowerCase()}`,
      () => {
        if (type === 'movie') {
          return fetchJson<{ results?: Record<string, unknown>[] }>(
            `/api/tmdb/search/movie?query=${encoded}`
          ).then((j) => (j.results ?? []).map((r) => parseTmdb(r, 'movie')));
        }
        if (type === 'series') {
          return firstSuccess<MediaModel[]>([
            async () => {
              const j = await fetchJson<{ results?: Record<string, unknown>[] }>(
                `/api/tmdb/search/tv?query=${encoded}`
              );
              return (j.results ?? []).map((r) => parseTmdb(r, 'series'));
            },
            async () => {
              const list = await fetchJson<Array<{ show?: Record<string, unknown> }>>(
                `/api/tvmaze/search/shows?q=${encoded}`
              );
              return list
                .map((item) => item.show)
                .filter((s): s is Record<string, unknown> => Boolean(s))
                .map(parseTvmaze);
            },
          ]);
        }
        return firstSuccess<MediaModel[]>([
          async () => {
            const data = await postAniList(
              `query ($search: String, $perPage: Int) { Page(page: 1, perPage: $perPage) { media(type: ANIME, search: $search, sort: SEARCH_MATCH, isAdult: false) { ${ANILIST_FIELDS} } } }`,
              { search: query, perPage: 20 }
            );
            return (data.Page?.media ?? []).map(parseAniList);
          },
          async () => {
            const j = await fetchJson<{ data?: Record<string, unknown>[] }>(
              `/api/jikan/anime?q=${encoded}&limit=20&sfw=true`
            );
            return (j.data ?? []).map(parseJikan);
          },
          async () => {
            const j = await fetchJson<{ data?: Record<string, unknown>[] }>(
              `/api/kitsu/anime?filter[text]=${encoded}&page[limit]=20`
            );
            return (j.data ?? []).map(parseKitsu);
          },
        ]);
      },
      3 * 60 * 1000
    );
  },

  details: (ref: MediaRef): Promise<MediaModel> =>
    withCache(
      `details:${ref.source}:${ref.type}:${ref.id}`,
      async () => {
        if (ref.source === 'tmdb') {
          const path =
            ref.type === 'movie' ? `/api/tmdb/movie/${ref.id}` : `/api/tmdb/tv/${ref.id}`;
          const json = await fetchJson<Record<string, unknown>>(path);
          return parseTmdb(json, ref.type);
        }
        if (ref.source === 'anilist') {
          const data = await postAniList(
            `query ($id: Int) { Media(id: $id, type: ANIME) { ${ANILIST_FIELDS} ${ANILIST_RELATIONS} } }`,
            { id: ref.id }
          );
          if (!data.Media) throw new Error('Anime not found.');
          return parseAniList(data.Media);
        }
        if (ref.source === 'jikan') {
          const j = await fetchJson<{ data?: Record<string, unknown> }>(
            `/api/jikan/anime/${ref.id}`
          );
          if (!j.data) throw new Error('Anime not found.');
          return parseJikan(j.data);
        }
        if (ref.source === 'kitsu') {
          const j = await fetchJson<{ data?: Record<string, unknown> }>(
            `/api/kitsu/anime/${ref.id}`
          );
          if (!j.data) throw new Error('Anime not found.');
          return parseKitsu(j.data);
        }
        const json = await fetchJson<Record<string, unknown>>(`/api/tvmaze/shows/${ref.id}`);
        return parseTvmaze(json);
      },
      10 * 60 * 1000
    ),
};

export const BdixApi = {
  async search(opts: {
    servers: BdixServer[];
    title: string;
    altTitles?: string[];
    year?: number;
    type: MediaType;
    season?: number;
    episode?: number;
  }): Promise<{ matches: BdixMatch[]; searchedServers: number }> {
    if (isBackendAvailable()) {
      try {
        const res = await fetch(apiUrl('/api/bdix/search'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            servers: opts.servers.map((s) => ({
              name: s.name,
              baseUrl: s.baseUrl,
              paths: s.paths,
              kind: s.kind,
              username: s.username,
              password: s.password,
            })),
            title: opts.title,
            altTitles: opts.altTitles ?? [],
            year: opts.year,
            type: opts.type,
            season: opts.season,
            episode: opts.episode,
          }),
        });
        const parsed = await parseJsonSafely<{ matches: BdixMatch[]; searchedServers: number }>(res);
        if (res.ok && parsed.ok) {
          return parsed.data;
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in native crawler
      }
    }
    return nativeBdixSearch(opts);
  },

  async browse(url: string): Promise<{ url: string; entries: BdixDirEntry[] }> {
    if (isBackendAvailable()) {
      try {
        const res = await fetch(apiUrl('/api/bdix/browse'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ url }),
        });
        const parsed = await parseJsonSafely<{ url?: string; entries?: BdixDirEntry[]; error?: string }>(res);
        if (res.ok && parsed.ok) {
          return { url: parsed.data.url || url, entries: parsed.data.entries || [] };
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in native browser
      }
    }
<<<<<<< HEAD
    return nativeBdixBrowse(url);
=======
    const res = await fetch(apiUrl('/api/bdix/browse'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url }),
    });
    const parsed = await parseJsonSafely<{
      url?: string;
      entries?: BdixDirEntry[];
      error?: string;
    }>(res);
    if (!res.ok || !parsed.ok) {
      throw new Error((parsed.ok ? parsed.data.error : undefined) || 'Could not browse directory.');
    }
    return { url: parsed.data.url || url, entries: parsed.data.entries || [] };
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
  },

  streamProxyUrl(rawUrl: string, referer?: string): string {
    const params = new URLSearchParams({ url: rawUrl });
    if (referer) params.set('referer', referer);
    return resolveProxyUrl(`/api/bdix/stream?${params.toString()}`, rawUrl);
  },
};

export const ExtractorApi = {
  async bestFreeStreamingDirectory(
    type: MediaType,
    refresh = false
  ): Promise<BestFreeStreamingDirectory> {
    if (isBackendAvailable()) {
      try {
        const qs = new URLSearchParams({ type });
        if (refresh) qs.set('refresh', '1');
        const res = await fetch(apiUrl(`/api/sources/bestfreestreaming?${qs.toString()}`));
        const parsed = await parseJsonSafely<BestFreeStreamingDirectory>(res);
        if (res.ok && parsed.ok) {
          return parsed.data;
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in directory fetcher
      }
    }
    return nativeBestFreeStreamingDirectory(type, refresh);
  },

  async extractSite(
    site: BestFreeStreamingSite,
    opts: {
      title: string;
      year?: number;
      type: MediaType;
      tmdbId?: number;
      anilistId?: number;
      malId?: number;
      season?: number;
      episode?: number;
    }
  ): Promise<{ site: BestFreeStreamingSite; streams: ExtractedStream[] }> {
    if (isBackendAvailable()) {
      try {
        const res = await fetch(apiUrl('/api/sources/extract-site'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            siteUrl: site.url,
            siteName: site.name,
            ...opts,
          }),
        });
        const parsed = await parseJsonSafely<{ site: BestFreeStreamingSite; streams: ExtractedStream[] }>(res);
        if (res.ok && parsed.ok) {
          return parsed.data;
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in extractor
      }
    }
<<<<<<< HEAD
    return nativeExtractSite(site, opts);
=======
    const res = await fetch(apiUrl('/api/sources/extract-site'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        siteUrl: site.url,
        siteName: site.name,
        ...opts,
      }),
    });
    const parsed = await parseJsonSafely<{
      site: BestFreeStreamingSite;
      streams: ExtractedStream[];
    }>(res);
    if (!res.ok || !parsed.ok) {
      return { site, streams: [] };
    }
    return parsed.data;
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
  },

  async extract(opts: {
    title: string;
    altTitles?: string[];
    year?: number;
    type: MediaType;
    tmdbId?: number;
    anilistId?: number;
    malId?: number;
    season?: number;
    episode?: number;
    mode?: 'bestfreestreaming' | 'registry';
    startIndex?: number;
    maxSites?: number;
    refresh?: boolean;
    siteIds?: string[];
  }): Promise<ScrapeResponse> {
    if (isBackendAvailable()) {
      try {
        const res = await fetch(apiUrl('/api/sources/extract'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(opts),
        });
        const parsed = await parseJsonSafely<ScrapeResponse>(res);
        if (res.ok && parsed.ok) {
          return parsed.data;
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in extractor
      }
    }
    return nativeExtractBatch(opts);
  },

  async unwrap(url: string): Promise<ExtractedStream[]> {
    if (isBackendAvailable()) {
      try {
        const res = await fetch(apiUrl('/api/sources/unwrap'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ url }),
        });
        const parsed = await parseJsonSafely<{ streams?: ExtractedStream[]; error?: string }>(res);
        if (res.ok && parsed.ok) {
          return parsed.data.streams || [];
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
        }
      } catch {
        // Fall through to built-in unwrapper
      }
    }
<<<<<<< HEAD
    return nativeUnwrapUrl(url);
=======
    const res = await fetch(apiUrl('/api/sources/unwrap'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ url }),
    });
    const parsed = await parseJsonSafely<{ streams?: ExtractedStream[]; error?: string }>(res);
    if (!res.ok || !parsed.ok) {
      throw new Error(
        (parsed.ok ? parsed.data.error : undefined) || 'Could not extract media from that link.'
      );
    }
    return parsed.data.streams || [];
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
  },

  liveProxyUrl(rawUrl: string, referer?: string): string {
    const params = new URLSearchParams({ url: rawUrl });
    if (referer) params.set('referer', referer);
    return resolveProxyUrl(`/api/live/proxy?${params.toString()}`, rawUrl);
  },
};

export const TorrentApi = {
  async search(opts: {
    title: string;
    altTitles?: string[];
    year?: number;
    type: MediaType;
    season?: number;
    episode?: number;
  }): Promise<TorrentSearchResult[]> {
    if (isBackendAvailable()) {
      try {
<<<<<<< HEAD
        const res = await fetch(apiUrl('/api/torrent/search'), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(opts),
        });
        const parsed = await parseJsonSafely<{ results?: TorrentSearchResult[] }>(res);
        if (parsed.ok && res.ok) {
          return parsed.data.results || [];
        }
        if (!parsed.ok && parsed.isHtml) {
          markBackendOffline();
=======
        const res = await fetch(
          `https://yts.mx/api/v2/list_movies.json?query_term=${encodeURIComponent(opts.title)}&limit=10`
        );
        const parsed = await parseJsonSafely<{
          data?: {
            movies?: Array<{
              id: number;
              title_long: string;
              torrents?: Array<{
                hash: string;
                quality: string;
                size: string;
                seeds: number;
                peers: number;
              }>;
            }>;
          };
        }>(res);
        if (parsed.ok) {
          const out: TorrentSearchResult[] = [];
          for (const mv of parsed.data.data?.movies ?? []) {
            for (const t of mv.torrents ?? []) {
              const magnet = `magnet:?xt=urn:btih:${t.hash}&dn=${encodeURIComponent(mv.title_long)}`;
              out.push({
                id: `yts-${mv.id}-${t.hash}`,
                source: 'YTS',
                title: `${mv.title_long} [${t.quality}]`,
                infoHash: t.hash.toLowerCase(),
                magnet,
                quality: t.quality,
                sizeLabel: t.size,
                seeds: t.seeds || 0,
                peers: t.peers || 0,
                score: t.seeds || 0,
              });
            }
          }
          if (out.length > 0) return out;
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
        }
      } catch {
        // Fall through to built-in multi-index search
      }
    }
    return nativeTorrentSearch(opts);
  },

  streamUrl(
    magnet: string,
    opts?: { season?: number; episode?: number; fileIndex?: number }
  ): string {
    const params = new URLSearchParams({ magnet });
    if (opts?.season != null) params.set('season', String(opts.season));
    if (opts?.episode != null) params.set('episode', String(opts.episode));
    if (opts?.fileIndex != null) params.set('fileIndex', String(opts.fileIndex));
    return apiUrl(`/api/torrent/stream?${params.toString()}`);
  },

  async status(infoHash: string): Promise<TorrentLiveInfo> {
    if (!isBackendAvailable()) {
      return { ready: false, progress: 0, downloadSpeed: 0, numPeers: 0 };
    }
    try {
      const res = await fetch(apiUrl(`/api/torrent/status?hash=${encodeURIComponent(infoHash)}`));
      const parsed = await parseJsonSafely<TorrentLiveInfo>(res);
      if (!res.ok || !parsed.ok) {
        return { ready: false, progress: 0, downloadSpeed: 0, numPeers: 0 };
      }
      return parsed.data;
    } catch {
      return { ready: false, progress: 0, downloadSpeed: 0, numPeers: 0 };
    }
  },
};
