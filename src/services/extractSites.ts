import type { MediaType } from '../types/media';

export interface ExtractSiteDef {
  id: string;
  name: string;
  url: string;
  category: 'movie_series' | 'anime' | 'both';
}

export const EXTRACT_SITES: ExtractSiteDef[] = [
  // Primary multi-source extractors
  { id: 'moviebox', name: 'MovieBox', url: 'https://moviebox.ng/', category: 'both' },
  { id: 'megaplay', name: 'MegaPlay', url: 'https://megaplay.buzz/', category: 'anime' },
  { id: 'vidsrc-icu', name: 'VidSrc.icu', url: 'https://vidsrc.icu/', category: 'both' },

  // Movies & Series free sites
  { id: 'movy', name: 'Movy.sx', url: 'https://www.movy.sx/', category: 'movie_series' },
  { id: 'cinejoy', name: 'CineJoy', url: 'https://cinejoy.pk/', category: 'movie_series' },
  { id: '7movies-ac', name: '7Movies.ac', url: 'https://7movies.ac/', category: 'movie_series' },
  { id: '7movies-ws', name: '7Movies.ws', url: 'https://7movies.ws/', category: 'movie_series' },
  { id: 'atlantic', name: 'Atlantic', url: 'https://atlantic.st/', category: 'movie_series' },
  {
    id: 'shuttletv-su',
    name: 'ShuttleTV.su',
    url: 'https://shuttletv.su/',
    category: 'movie_series',
  },
  {
    id: 'shuttletv-pk',
    name: 'ShuttleTV.pk',
    url: 'https://shuttletv.pk/',
    category: 'movie_series',
  },
  {
    id: 'shuttletv-me',
    name: 'ShuttleTV.me',
    url: 'https://shuttletv.me/',
    category: 'movie_series',
  },
  { id: 'flystream', name: 'FlyStream', url: 'https://flystream.net/', category: 'movie_series' },
  { id: 'vivarium', name: 'Vivarium', url: 'https://vivarium.su/', category: 'movie_series' },
  {
    id: 'rivestream-app',
    name: 'RiveStream.app',
    url: 'https://www.rivestream.app/',
    category: 'both',
  },
  { id: 'rivestream-ru', name: 'RiveStream.ru', url: 'https://rivestream.ru/', category: 'both' },
  {
    id: 'rivestream-win',
    name: 'RiveStream.win',
    url: 'https://rivestream.win/',
    category: 'both',
  },
  {
    id: 'corsflix-watch',
    name: 'CorsFlix Watch',
    url: 'https://watch.corsflix.net/',
    category: 'movie_series',
  },
  {
    id: 'corsflix-net',
    name: 'CorsFlix.net',
    url: 'https://corsflix.net/',
    category: 'movie_series',
  },
  {
    id: 'corsflix-dpdns',
    name: 'CorsFlix Alt',
    url: 'https://watch.corsflix.dpdns.org/',
    category: 'movie_series',
  },
  { id: 'flixer-gd', name: 'Flixer.gd', url: 'https://flixer.gd/', category: 'movie_series' },
  { id: 'flixer-su', name: 'Flixer.su', url: 'https://flixer.su/', category: 'movie_series' },
  { id: 'flixer-cx', name: 'Flixer.cx', url: 'https://flixer.cx/', category: 'movie_series' },
  { id: 'hexa', name: 'Hexa.su', url: 'https://hexa.su/', category: 'movie_series' },
  { id: 'meowtv', name: 'MeowTV', url: 'https://meowtv.ru/', category: 'movie_series' },
  {
    id: 'flickystream',
    name: 'FlickyStream',
    url: 'https://flickystream.mov/',
    category: 'movie_series',
  },
  { id: 'arrowtv', name: 'ArrowTV', url: 'https://arrowtv.net/', category: 'movie_series' },
  { id: 'neonflix', name: 'NeonFlix', url: 'https://neonflix.st/', category: 'movie_series' },
  { id: 'flikhub', name: 'FlikHub', url: 'https://www.flikhub.net/', category: 'movie_series' },
  { id: 'chillflix', name: 'ChillFlix', url: 'https://chillflix.lol/', category: 'movie_series' },
  { id: 'vuflix', name: 'VuFlix', url: 'https://vuflix.co/', category: 'movie_series' },
  { id: 'toflix', name: 'ToFlix', url: 'https://toflix.co/', category: 'movie_series' },
  { id: 'cinelite', name: 'CineLite', url: 'https://cinelite.xyz/', category: 'movie_series' },
  { id: 'streamo', name: 'Streamo', url: 'https://streamo.st/', category: 'movie_series' },
  { id: 'dulo', name: 'Dulo.mov', url: 'https://dulo.mov/', category: 'movie_series' },
  { id: 'movienight', name: 'MovieNight', url: 'https://movienig.ht/', category: 'movie_series' },
  {
    id: 'way2movies-beta',
    name: 'Way2Movies Beta',
    url: 'https://beta.way2movies.live/',
    category: 'movie_series',
  },
  {
    id: 'way2movies',
    name: 'Way2Movies',
    url: 'https://way2movies.live/',
    category: 'movie_series',
  },
  { id: 'reelix', name: 'Reelix', url: 'https://reelix.ac/', category: 'movie_series' },
  { id: 'coreflix', name: 'CoreFlix', url: 'https://coreflix.tv/', category: 'movie_series' },
  { id: 'spacedom', name: 'SpaceDom', url: 'https://spacedom.live/', category: 'movie_series' },

  // Anime free sites
  { id: '0neko', name: '0neko', url: 'https://0neko.cc/', category: 'anime' },
  { id: '123animes', name: '123animes', url: 'https://w1.123animes.ru/', category: 'anime' },
  { id: '1anime', name: '1anime', url: 'https://1anime.app/', category: 'anime' },
  { id: '2dhive', name: '2dhive', url: 'https://2dhive.com/', category: 'anime' },
  { id: '4animo', name: '4animo', url: 'https://4animo.xyz/', category: 'anime' },
  { id: '9ime', name: '9ime', url: 'https://9ime.live/', category: 'anime' },
  { id: 'acgrip', name: 'acg.rip', url: 'https://acg.rip/', category: 'anime' },
  { id: 'allmanga', name: 'AllManga', url: 'https://allmanga.to/', category: 'anime' },
  { id: 'anidl', name: 'AniDL', url: 'https://anidl.org/', category: 'anime' },
  { id: 'anikage', name: 'AniKage', url: 'https://anikage.cc/', category: 'anime' },
  { id: 'anirena', name: 'AniRena', url: 'https://www.anirena.com/', category: 'anime' },
  { id: 'anisurge', name: 'AniSurge', url: 'https://anisurge.lol/', category: 'anime' },
  { id: 'anitube', name: 'AniTube', url: 'https://anitube.in.ua/', category: 'anime' },
  { id: 'anichan', name: 'AniChan', url: 'https://anichan.to/', category: 'anime' },
  { id: 'anicloud', name: 'AniCloud', url: 'https://anicloud.xyz/', category: 'anime' },
  { id: 'anidoor', name: 'AniDoor', url: 'https://anidoor.me/', category: 'anime' },
];

export function getExtractSitesForType(type: MediaType): ExtractSiteDef[] {
  if (type === 'anime') {
    return EXTRACT_SITES.filter((s) => s.category === 'anime' || s.category === 'both');
  }
  return EXTRACT_SITES.filter((s) => s.category === 'movie_series' || s.category === 'both');
}
