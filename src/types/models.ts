import type { MediaModel } from './media';

export type WatchStatus = 'inProgress' | 'completed' | 'planToWatch' | 'dropped';

export interface UserPreferences {
  preferredQuality: string;
  preferredAudioLanguage: string;
  preferredSubtitleLanguage: string;
  autoPlayNext: boolean;
  enableHardwareAcceleration: boolean;
  defaultPlaybackSpeed: number;
  favoriteGenres: string[];
}

export interface LibraryItem {
  media: MediaModel;
  status: WatchStatus;
  lastWatchedAt: string;
  positionMs: number;
  durationMs: number;
  isFavorite: boolean;
}

export function getLibraryProgress(item: LibraryItem): number {
  if (item.durationMs <= 0) return 0;
  return Math.max(0, Math.min(1, item.positionMs / item.durationMs));
}

export interface BdixServer {
  name: string;
  baseUrl: string;
  paths: string[];
  enabled: boolean;
  origin: 'seed' | 'user' | 'scan' | 'imported';
  kind: 'listing' | 'mediaServer';
  username?: string;
  password?: string;
}

export interface BdixProbeResult {
  reachable: boolean;
  latencyMs?: number;
  statusCode?: number;
  score: number;
  error?: string;
  kind: 'listing' | 'mediaServer';
  serverHint?: string;
}

export interface BdixCatalogEntry {
  number: number;
  name: string;
  links: string[];
}

export interface BdixMatch {
  serverName: string;
  serverUrl: string;
  title: string;
  url: string;
  kind: 'listing' | 'mediaServer';
  pathLabel: string;
  score: number;
  sizeLabel?: string;
  season?: number;
  episode?: number;
}

export interface BdixDirEntry {
  name: string;
  url: string;
  isDir: boolean;
  isVideo: boolean;
  sizeLabel?: string;
}

export interface LiveChannel {
  id: string;
  name: string;
  url: string;
  logo?: string;
  group?: string;
  headers: Record<string, string>;
}

export type LiveSourceKind = 'm3u' | 'json';

export interface LiveSourceDef {
  id: string;
  name: string;
  kind: LiveSourceKind;
  defaultGroup: string;
}

export const LIVE_SOURCES: LiveSourceDef[] = [
  { id: 's1', name: 'Source 1', kind: 'm3u', defaultGroup: 'Bangladesh' },
  { id: 's2', name: 'Source 2', kind: 'json', defaultGroup: 'Other' },
  { id: 's3', name: 'Source 3', kind: 'm3u', defaultGroup: 'Bangladesh' },
];

export type DownloadStatus =
  | 'pending'
  | 'downloading'
  | 'paused'
  | 'completed'
  | 'failed'
  | 'cancelled';

export type DownloadPriority = 'low' | 'normal' | 'high';
export type DownloadSourceType = 'http' | 'bdix' | 'torrent';

export interface DownloadedSubtitle {
  url: string;
  label: string;
  language?: string;
}

export interface DownloadTask {
  id: string;
  url: string;
  title: string;
  fileName: string;
  posterUrl?: string;
  totalBytes: number;
  downloadedBytes: number;
  speedBytesPerSec: number;
  status: DownloadStatus;
  priority: DownloadPriority;
  sourceType: DownloadSourceType;
  error?: string;
  resumable: boolean;
  createdAt: string;
  completedAt?: string;
  quality?: string;
  format?: string;
  mediaId?: string;
  mediaType?: string;
  seasonNumber?: number;
  episodeNumber?: number;
  subtitles: DownloadedSubtitle[];
}

export type TorrentFilePriority = 'skip' | 'low' | 'normal' | 'high';

export interface TorrentFileEntry {
  index: number;
  name: string;
  size: number;
  isStreamable: boolean;
  priority: TorrentFilePriority;
  downloadedBytes: number;
}

export interface TorrentStatus {
  id: number;
  name: string;
  sourceInput: string;
  stateLabel: string;
  progress: number;
  downloadRate: number;
  uploadRate: number;
  totalDone: number;
  totalWanted: number;
  peers: number;
  seeds: number;
  isPaused: boolean;
  isFinished: boolean;
  hasMetadata: boolean;
  error?: string;
  infoHash?: string;
  files: TorrentFileEntry[];
}

export interface TrackOption {
  code: string;
  label: string;
  mode?: 'sub' | 'dub';
}

export interface SourceStream {
  label: string;
  url: string;
  isEmbed: boolean;
  audio?: string; // e.g., 'sub', 'dub', 'en', 'hi'
  audioLabel?: string; // e.g., 'Japanese (Sub)', 'English Dub', 'Hindi Dub'
  audioOptions?: TrackOption[];
  subtitleOptions?: TrackOption[];
  headers?: Record<string, string>;
}

export interface SourceProviderDef {
  id: string;
  name: string;
  priority: number;
  instant: boolean;
  manualOnly?: boolean;
  sandboxSafe?: boolean;
  supportsAudio?: TrackOption[];
  supportsSubtitles?: TrackOption[];
  supports: (media: MediaModel) => boolean;
  resolve: (media: MediaModel, opts?: { audio?: string; subtitle?: string }) => SourceStream[];
}

export interface ProviderCatalogItem {
  id: string;
  name: string;
  kind: string;
  base: string;
  related?: string[];
  state: string;
}

export interface PlaybackRequest {
  url: string;
  title: string;
  isLive?: boolean;
  isEmbed?: boolean;
  headers?: Record<string, string>;
  media?: MediaModel;
}

export interface ExtractedSubtitle {
  label: string;
  url: string;
  lang?: string;
}

export interface ExtractedStream {
  id: string;
  provider: string;
  label: string;
  url: string;
  kind: 'hls' | 'mp4' | 'embed';
  quality?: string;
  audio?: string;
  referer?: string;
  subtitles?: ExtractedSubtitle[];
  score: number;
}

export interface BestFreeStreamingSite {
  id: string;
  name: string;
  url: string;
  base: string;
}

export interface BestFreeStreamingDirectory {
  source: string;
  category: string;
  updatedAt: number;
  fromFallback?: boolean;
  count: number;
  sites: BestFreeStreamingSite[];
}

export interface ScrapeAttempt {
  name: string;
  url: string;
  found: number;
  direct: boolean;
}

export interface ScrapeResponse {
  streams: ExtractedStream[];
  checkedProviders: string[];
  notes: string[];
  attempts?: ScrapeAttempt[];
  totalSites?: number;
  nextIndex?: number;
  directoryUpdatedAt?: number;
}

export interface TorrentSearchResult {
  id: string;
  source: 'YTS' | 'APIBay' | 'Nyaa' | 'EZTV' | 'Torrentio';
  title: string;
  infoHash: string;
  magnet: string;
  quality?: string;
  sizeLabel: string;
  seeds: number;
  peers: number;
  season?: number;
  episode?: number;
  score: number;
}

export interface TorrentLiveInfo {
  ready: boolean;
  name?: string;
  progress: number;
  downloadSpeed: number;
  numPeers: number;
  fileName?: string;
  fileSize?: number;
  files?: Array<{ index: number; name: string; size: number; isVideo: boolean }>;
}

export type ActiveTab =
  | 'home'
  | 'search'
  | 'drama'
  | 'live_tv'
  | 'library'
  | 'bdix'
  | 'torrents';

export type OverlayRoute =
  | { type: 'details'; media: MediaModel }
  | { type: 'source_player'; media: MediaModel }
  | { type: 'player'; source: PlaybackRequest }
  | { type: 'downloads'; initialTab?: number }
  | { type: 'settings' }
  | { type: 'providers' };
