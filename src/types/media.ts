export type MetadataSource = 'tmdb' | 'anilist' | 'jikan' | 'kitsu' | 'tvmaze';
export type MediaType = 'movie' | 'series' | 'anime';

export const MEDIA_TYPE_LABEL: Record<MediaType, string> = {
  movie: 'Movie',
  series: 'TV Series',
  anime: 'Anime',
};

export interface MediaRef {
  source: MetadataSource;
  type: MediaType;
  id: number;
}

export type MediaRelationKind = 'season' | 'spinoff' | 'special';

export interface MediaRelation {
  kind: MediaRelationKind;
  relationType: string;
  label: string;
  media: MediaModel;
}

export interface MediaModel {
  source: MetadataSource;
  type: MediaType;
  sourceId: number;
  malId?: number;
  title: string;
  originalTitle?: string;
  altTitles: string[];
  overview: string;
  posterUrl?: string;
  backdropUrl?: string;
  rating: number;
  genres: string[];
  year?: number;
  episodeCount?: number;
  status?: string;
  format?: string;
  seasonNumber?: number;
  episodeNumber?: number;
  relations?: MediaRelation[];
}

export interface TmdbSeason {
  id: number;
  name: string;
  seasonNumber: number;
  episodeCount: number;
}

export interface TmdbEpisode {
  id: number;
  name: string;
  episodeNumber: number;
  overview: string;
  stillUrl?: string;
}

export interface AnimeEpisodeInfo {
  number: number;
  title: string;
  filler?: boolean;
}

export function mediaUid(media: Pick<MediaModel, 'source' | 'type' | 'sourceId'>): string {
  return `${media.source}:${media.type}:${media.sourceId}`;
}

export function baseTitle(title: string): string {
  return title
    .replace(/\s+S\d{1,2}E\d{1,3}.*$/i, '')
    .replace(/\s+Episode\s+\d+.*$/i, '')
    .trim();
}

export function tmdbEpisodeMedia(
  base: MediaModel,
  opts: { season: number; episode: number; episodeName?: string; overview?: string; still?: string }
): MediaModel {
  const code = `S${String(opts.season).padStart(2, '0')}E${String(opts.episode).padStart(2, '0')}`;
  return {
    ...base,
    title: `${baseTitle(base.title)} ${code}${opts.episodeName ? ` - ${opts.episodeName}` : ''}`,
    overview: opts.overview ?? base.overview,
    backdropUrl: opts.still ?? base.backdropUrl,
    seasonNumber: opts.season,
    episodeNumber: opts.episode,
  };
}

export function animeEpisodeMedia(base: MediaModel, episode: number, epTitle?: string): MediaModel {
  return {
    ...base,
    title: `${baseTitle(base.title)} Episode ${episode}${epTitle ? ` - ${epTitle}` : ''}`,
    episodeNumber: episode,
  };
}
