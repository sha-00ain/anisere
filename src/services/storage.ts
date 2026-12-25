import type {
  BdixServer,
  DownloadTask,
  LibraryItem,
  TorrentStatus,
  UserPreferences,
} from '../types/models';

const KEYS = {
  library: 'anisere_library_v1',
  prefs: 'anisere_prefs_v1',
  bdix: 'anisere_bdix_servers_v1',
  downloads: 'anisere_downloads_v1',
  maxConcurrent: 'anisere_dl_concurrency_v1',
  torrents: 'anisere_torrents_v1',
  liveSource: 'anisere_live_source_v1',
  liveFavorites: 'anisere_live_favs_v1',
  liveRecents: 'anisere_live_recents_v1',
  logs: 'anisere_error_log_v1',
  lastProvider: 'anisere_last_provider_v1',
};

function readJson<T>(key: string, fallback: T): T {
  try {
    const raw = window.localStorage.getItem(key);
    if (!raw) return fallback;
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

function writeJson(key: string, value: unknown): void {
  try {
    window.localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // ignore storage quota errors
  }
}

export const Storage = {
  loadLibrary: (): LibraryItem[] => readJson<LibraryItem[]>(KEYS.library, []),
  saveLibrary: (items: LibraryItem[]) => writeJson(KEYS.library, items),

  loadPrefs: (): UserPreferences =>
    readJson<UserPreferences>(KEYS.prefs, {
      preferredQuality: 'auto',
      preferredAudioLanguage: 'auto',
      preferredSubtitleLanguage: 'en',
      autoPlayNext: true,
      enableHardwareAcceleration: true,
      defaultPlaybackSpeed: 1.0,
      favoriteGenres: [],
    }),
  savePrefs: (prefs: UserPreferences) => writeJson(KEYS.prefs, prefs),

  loadBdixServers: (): BdixServer[] => readJson<BdixServer[]>(KEYS.bdix, []),
  saveBdixServers: (servers: BdixServer[]) => writeJson(KEYS.bdix, servers),

  loadDownloads: (): DownloadTask[] => readJson<DownloadTask[]>(KEYS.downloads, []),
  saveDownloads: (tasks: DownloadTask[]) => writeJson(KEYS.downloads, tasks),

  loadMaxConcurrent: (): number => {
    const val = readJson<number>(KEYS.maxConcurrent, 2);
    return Math.min(4, Math.max(1, Number(val) || 2));
  },
  saveMaxConcurrent: (n: number) => writeJson(KEYS.maxConcurrent, n),

  loadTorrents: (): TorrentStatus[] => readJson<TorrentStatus[]>(KEYS.torrents, []),
  saveTorrents: (items: TorrentStatus[]) => writeJson(KEYS.torrents, items),

  loadLiveSource: (): string => readJson<string>(KEYS.liveSource, 's2'),
  saveLiveSource: (id: string) => writeJson(KEYS.liveSource, id),

  loadLiveFavorites: (): string[] => readJson<string[]>(KEYS.liveFavorites, []),
  saveLiveFavorites: (ids: string[]) => writeJson(KEYS.liveFavorites, ids),

  loadLiveRecents: (): string[] => readJson<string[]>(KEYS.liveRecents, []),
  saveLiveRecents: (ids: string[]) => writeJson(KEYS.liveRecents, ids),

  loadLogs: (): string[] => readJson<string[]>(KEYS.logs, []),
  saveLogs: (lines: string[]) => writeJson(KEYS.logs, lines.slice(-200)),

  loadLastProvider: (): string | null => readJson<string | null>(KEYS.lastProvider, null),
  saveLastProvider: (id: string) => writeJson(KEYS.lastProvider, id),
};
