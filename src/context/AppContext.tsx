<<<<<<< HEAD
import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { fetchServerConfig } from '../services/api';
=======
import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { fetchServerConfig, clearApiCache } from '../services/api';
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
import {
  apiUrl,
  isBackendAvailable,
  markBackendOffline,
  parseJsonSafely,
  resolveProxyUrl,
} from '../services/apiBase';
import { nativeBdixProbe } from '../services/nativeEngines';
import { deduplicateChannels, parseLiveJson, parseM3u } from '../services/liveTvParser';
import { OfflineStore } from '../services/offlineStore';
import { Storage } from '../services/storage';
import type { MediaModel } from '../types/media';
import { mediaUid } from '../types/media';
import type {
  ActiveTab,
  BdixProbeResult,
  BdixServer,
  DownloadPriority,
  DownloadSourceType,
  DownloadTask,
  LibraryItem,
  LiveChannel,
  OverlayRoute,
  PlaybackRequest,
  TorrentFilePriority,
  TorrentStatus,
} from '../types/models';
import { LIVE_SOURCES } from '../types/models';

export interface LiveSourceState {
  channels: LiveChannel[];
  total: number;
  checked: number;
  syncing: boolean;
  fromSeed?: boolean;
  lastSync?: number;
  error?: string;
}

interface AppContextValue {
  // Server config
  appVersion: string;
  tmdbConfigured: boolean;
  backendAvailable: boolean;

  // Navigation
  activeTab: ActiveTab;
  setActiveTab: (tab: ActiveTab) => void;
  navigateBack: () => boolean;
  quickSearchOpen: boolean;
  setQuickSearchOpen: (open: boolean) => void;
  overlayStack: OverlayRoute[];
  pushOverlay: (route: OverlayRoute) => void;
  popOverlay: () => void;
  clearOverlays: () => void;
  openDetails: (media: MediaModel) => void;
  openSourcePlayer: (media: MediaModel) => void;
  openDirectPlayer: (source: PlaybackRequest) => void;

  // Toast
  toastMessage: string | null;
  showToast: (msg: string) => void;

  // Error log
  logs: string[];
  addLog: (msg: string) => void;
  clearLogs: () => void;

  // Personalization / Library
  library: LibraryItem[];
  toggleFavorite: (media: MediaModel) => void;
  isFavorite: (uid: string) => boolean;
  toggleWatchlist: (media: MediaModel) => void;
  isInWatchlist: (uid: string) => boolean;
  recordPlayback: (media: MediaModel, positionMs: number, durationMs: number) => void;
  removeFromLibrary: (uid: string) => void;

  // BDIX
  bdixServers: BdixServer[];
  bdixHealth: Record<string, BdixProbeResult>;
  bdixChecking: boolean;
  bdixLastChecked: number | null;
  addBdixServer: (server: BdixServer) => void;
  addBdixServersBulk: (servers: BdixServer[]) => number;
  removeBdixServer: (baseUrl: string) => void;
  toggleBdixServer: (baseUrl: string, enabled: boolean) => void;
  refreshBdixHealth: () => Promise<void>;
  clearBdixCaches: () => void;

  // Live TV
  liveSelectedSource: string;
  liveCategory: string;
  setLiveCategory: (cat: string) => void;
  liveStates: Record<string, LiveSourceState>;
  liveFavorites: string[];
  liveRecents: string[];
  selectLiveSource: (id: string) => void;
  refreshLiveSource: (id?: string) => Promise<void>;
  toggleLiveFavorite: (channelId: string) => void;
  addLiveRecent: (channelId: string) => void;

  // Downloads
  downloads: DownloadTask[];
  maxConcurrentDownloads: number;
  setMaxConcurrentDownloads: (n: number) => void;
  addDownload: (opts: {
    url: string;
    title: string;
    posterUrl?: string;
    quality?: string;
    format?: string;
    sourceType?: DownloadSourceType;
    priority?: DownloadPriority;
    media?: MediaModel;
  }) => DownloadTask;
  pauseDownload: (id: string) => void;
  resumeDownload: (id: string) => void;
  cancelDownload: (id: string) => void;
  removeDownload: (id: string) => void;
  setDownloadPriority: (id: string, priority: DownloadPriority) => void;
  retryAllFailedDownloads: () => void;
  clearDownloadHistory: () => void;
  playOfflineDownload: (task: DownloadTask) => Promise<void>;

  // Torrents
  torrents: TorrentStatus[];
  addTorrent: (input: string, titleHint?: string) => TorrentStatus;
  pauseTorrent: (id: number) => void;
  resumeTorrent: (id: number) => void;
  removeTorrent: (id: number) => void;
  setTorrentFilePriority: (id: number, fileIndex: number, priority: TorrentFilePriority) => void;
}

const AppContext = createContext<AppContextValue | null>(null);

export function AppProvider({ children }: { children: React.ReactNode }) {
  const [appVersion, setAppVersion] = useState('0.7.0+8');
  const [tmdbConfigured, setTmdbConfigured] = useState(false);
  const [backendAvailable, setBackendAvailable] = useState<boolean>(() => isBackendAvailable());

  const [activeTab, setActiveTabState] = useState<ActiveTab>('home');
  const [tabHistory, setTabHistory] = useState<ActiveTab[]>([]);
  const [quickSearchOpen, setQuickSearchOpen] = useState(false);
  const [overlayStack, setOverlayStack] = useState<OverlayRoute[]>([]);

  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const toastTimerRef = useRef<number | null>(null);

  const [logs, setLogs] = useState<string[]>(() => Storage.loadLogs());
  const [library, setLibrary] = useState<LibraryItem[]>(() => Storage.loadLibrary());

  const [bdixServers, setBdixServers] = useState<BdixServer[]>(() => Storage.loadBdixServers());
  const [bdixHealth, setBdixHealth] = useState<Record<string, BdixProbeResult>>({});
  const [bdixChecking, setBdixChecking] = useState(false);
  const [bdixLastChecked, setBdixLastChecked] = useState<number | null>(null);

<<<<<<< HEAD
  const [liveSelectedSource, setLiveSelectedSource] = useState<string>(() => Storage.loadLiveSource());
  const [liveCategory, setLiveCategory] = useState<string>('All');
=======
  const [liveSelectedSource, setLiveSelectedSource] = useState<string>(() =>
    Storage.loadLiveSource()
  );
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
  const [liveStates, setLiveStates] = useState<Record<string, LiveSourceState>>({});
  const [liveFavorites, setLiveFavorites] = useState<string[]>(() => Storage.loadLiveFavorites());
  const [liveRecents, setLiveRecents] = useState<string[]>(() => Storage.loadLiveRecents());

  const [downloads, setDownloads] = useState<DownloadTask[]>(() =>
    Storage.loadDownloads().map((t) =>
      t.status === 'downloading' ? { ...t, status: 'paused', speedBytesPerSec: 0 } : t
    )
  );
  const [maxConcurrentDownloads, setMaxConcurrentState] = useState<number>(() =>
    Storage.loadMaxConcurrent()
  );
  const abortControllersRef = useRef<Map<string, AbortController>>(new Map());
  const activeDownloadIdsRef = useRef<Set<string>>(new Set());

  const [torrents, setTorrents] = useState<TorrentStatus[]>(() => Storage.loadTorrents());

  const addLog = useCallback((msg: string) => {
    const entry = `[${new Date().toISOString().slice(11, 19)}] ${msg}`;
    setLogs((prev) => {
      const next = [...prev, entry].slice(-200);
      Storage.saveLogs(next);
      return next;
    });
  }, []);

  const clearLogs = useCallback(() => {
    setLogs([]);
    Storage.saveLogs([]);
  }, []);

  const showToast = useCallback((msg: string) => {
    setToastMessage(msg);
    if (toastTimerRef.current) {
      window.clearTimeout(toastTimerRef.current);
    }
    toastTimerRef.current = window.setTimeout(() => {
      setToastMessage(null);
      toastTimerRef.current = null;
    }, 2800);
  }, []);

  useEffect(() => {
    fetchServerConfig().then((cfg) => {
      setAppVersion(cfg.appVersion);
      setTmdbConfigured(cfg.tmdbConfigured);
      setBackendAvailable(cfg.backendAvailable);
    });
  }, []);

  const setActiveTab = useCallback(
    (tab: ActiveTab) => {
      setOverlayStack([]);
      setQuickSearchOpen(false);
      setActiveTabState((current) => {
        if (current !== tab) {
          setTabHistory((prev) => [...prev.slice(-14), current]);
        }
        return tab;
      });
    },
    []
  );

  const pushOverlay = useCallback((route: OverlayRoute) => {
    setOverlayStack((prev) => [...prev, route]);
  }, []);

  const popOverlay = useCallback(() => {
    setOverlayStack((prev) => prev.slice(0, -1));
  }, []);

  const clearOverlays = useCallback(() => {
    setOverlayStack([]);
  }, []);

  const navigateBack = useCallback((): boolean => {
    if (quickSearchOpen) {
      setQuickSearchOpen(false);
      return true;
    }
    if (overlayStack.length > 0) {
      setOverlayStack((prev) => prev.slice(0, -1));
      return true;
    }
    if (activeTab === 'live_tv' && liveCategory !== 'All') {
      setLiveCategory('All');
      return true;
    }
    if (tabHistory.length > 0) {
      const prevTab = tabHistory[tabHistory.length - 1];
      setTabHistory((prev) => prev.slice(0, -1));
      setActiveTabState(prevTab);
      return true;
    }
    if (activeTab !== 'home') {
      setActiveTabState('home');
      return true;
    }
    return false;
  }, [activeTab, liveCategory, overlayStack.length, quickSearchOpen, tabHistory]);

  const navigateBackRef = useRef(navigateBack);
  navigateBackRef.current = navigateBack;

  useEffect(() => {
    const win = window as unknown as { __anisereHandleBack?: () => boolean };
    win.__anisereHandleBack = () => navigateBackRef.current();
    return () => {
      delete win.__anisereHandleBack;
    };
  }, []);

  const openDetails = useCallback(
    (media: MediaModel) => pushOverlay({ type: 'details', media }),
    [pushOverlay]
  );

  const openSourcePlayer = useCallback(
    (media: MediaModel) => pushOverlay({ type: 'source_player', media }),
    [pushOverlay]
  );

  const openDirectPlayer = useCallback(
    (source: PlaybackRequest) => pushOverlay({ type: 'player', source }),
    [pushOverlay]
  );

  // Library / personalization
  const saveLib = useCallback((updater: (prev: LibraryItem[]) => LibraryItem[]) => {
    setLibrary((prev) => {
      const next = updater(prev);
      Storage.saveLibrary(next);
      return next;
    });
  }, []);

  const toggleFavorite = useCallback(
    (media: MediaModel) => {
      const uid = mediaUid(media);
      let becameFav = true;
      saveLib((prev) => {
        const idx = prev.findIndex((item) => mediaUid(item.media) === uid);
        if (idx >= 0) {
          becameFav = !prev[idx].isFavorite;
          const next = [...prev];
          next[idx] = { ...next[idx], isFavorite: becameFav, media };
          return next;
        }
        return [
          {
            media,
            status: 'planToWatch',
            lastWatchedAt: new Date().toISOString(),
            positionMs: 0,
            durationMs: 0,
            isFavorite: true,
          },
          ...prev,
        ];
      });
      showToast(
        becameFav
          ? `Added "${media.title}" to favorites.`
          : `Removed "${media.title}" from favorites.`
      );
    },
    [saveLib, showToast]
  );

  const isFavorite = useCallback(
    (uid: string) => library.some((item) => mediaUid(item.media) === uid && item.isFavorite),
    [library]
  );

  const toggleWatchlist = useCallback(
    (media: MediaModel) => {
      const uid = mediaUid(media);
      let added = true;
      saveLib((prev) => {
        const idx = prev.findIndex((item) => mediaUid(item.media) === uid);
        if (idx >= 0) {
          if (prev[idx].status === 'planToWatch') {
            added = false;
            return prev.filter((_, i) => i !== idx);
          }
          const next = [...prev];
          next[idx] = { ...next[idx], status: 'planToWatch', media };
          return next;
        }
        return [
          {
            media,
            status: 'planToWatch',
            lastWatchedAt: new Date().toISOString(),
            positionMs: 0,
            durationMs: 0,
            isFavorite: false,
          },
          ...prev,
        ];
      });
      showToast(
        added ? `Saved "${media.title}" to watchlist.` : `Removed "${media.title}" from watchlist.`
      );
    },
    [saveLib, showToast]
  );

  const isInWatchlist = useCallback(
    (uid: string) =>
      library.some((item) => mediaUid(item.media) === uid && item.status === 'planToWatch'),
    [library]
  );

  const recordPlayback = useCallback(
    (media: MediaModel, positionMs: number, durationMs: number) => {
      const uid = mediaUid(media);
      const pct = durationMs > 0 ? positionMs / durationMs : 0;
      const status = pct >= 0.9 ? 'completed' : 'inProgress';
      saveLib((prev) => {
        const idx = prev.findIndex((item) => mediaUid(item.media) === uid);
        const existingFav = idx >= 0 ? prev[idx].isFavorite : false;
        const entry: LibraryItem = {
          media,
          status,
          lastWatchedAt: new Date().toISOString(),
          positionMs: Math.max(0, Math.floor(positionMs)),
          durationMs: Math.max(0, Math.floor(durationMs)),
          isFavorite: existingFav,
        };
        if (idx >= 0) {
          const rest = prev.filter((_, i) => i !== idx);
          return [entry, ...rest];
        }
        return [entry, ...prev];
      });
    },
    [saveLib]
  );

  const removeFromLibrary = useCallback(
    (uid: string) => {
      saveLib((prev) => prev.filter((item) => mediaUid(item.media) !== uid));
    },
    [saveLib]
  );

  // BDIX
  const saveBdix = useCallback((updater: (prev: BdixServer[]) => BdixServer[]) => {
    setBdixServers((prev) => {
      const next = updater(prev);
      Storage.saveBdixServers(next);
      return next;
    });
  }, []);

  const addBdixServer = useCallback(
    (server: BdixServer) => {
      saveBdix((prev) => {
        if (prev.some((s) => s.baseUrl === server.baseUrl)) return prev;
        return [server, ...prev];
      });
      showToast(`Added ${server.name}`);
    },
    [saveBdix, showToast]
  );

  const addBdixServersBulk = useCallback(
    (incoming: BdixServer[]): number => {
      let addedCount = 0;
      saveBdix((prev) => {
        const existing = new Set(prev.map((s) => s.baseUrl));
        const unique = incoming.filter((s) => {
          if (existing.has(s.baseUrl)) return false;
          existing.add(s.baseUrl);
          return true;
        });
        addedCount = unique.length;
        return [...prev, ...unique];
      });
      return addedCount;
    },
    [saveBdix]
  );

  const removeBdixServer = useCallback(
    (baseUrl: string) => {
      saveBdix((prev) => prev.filter((s) => s.baseUrl !== baseUrl));
      setBdixHealth((prev) => {
        const next = { ...prev };
        delete next[baseUrl];
        return next;
      });
    },
    [saveBdix]
  );

  const toggleBdixServer = useCallback(
    (baseUrl: string, enabled: boolean) => {
      saveBdix((prev) => prev.map((s) => (s.baseUrl === baseUrl ? { ...s, enabled } : s)));
    },
    [saveBdix]
  );

  const refreshBdixHealth = useCallback(async () => {
    const enabled = bdixServers.filter((s) => s.enabled);
    if (enabled.length === 0) {
      setBdixLastChecked(Date.now());
      return;
    }
    setBdixChecking(true);
    try {
      const results: Record<string, BdixProbeResult> = {};
      await Promise.all(
        enabled.slice(0, 20).map(async (server) => {
          try {
            if (isBackendAvailable()) {
              const res = await fetch(apiUrl('/api/bdix/probe'), {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ url: server.baseUrl }),
              });
              const parsed = await parseJsonSafely<BdixProbeResult>(res);
              if (res.ok && parsed.ok) {
                results[server.baseUrl] = parsed.data;
                return;
              }
              if (!parsed.ok && parsed.isHtml) {
                markBackendOffline();
              }
            }
            results[server.baseUrl] = await nativeBdixProbe(server.baseUrl);
          } catch {
            results[server.baseUrl] = await nativeBdixProbe(server.baseUrl);
          }
        })
      );
      setBdixHealth((prev) => ({ ...prev, ...results }));
      setBdixLastChecked(Date.now());
    } finally {
      setBdixChecking(false);
    }
  }, [bdixServers]);

  const clearBdixCaches = useCallback(() => {
    setBdixHealth({});
    setBdixLastChecked(null);
    showToast('BDIX caches cleared.');
  }, [showToast]);

  // Live TV
  const refreshLiveSource = useCallback(
    async (id?: string) => {
      const sourceId = id || liveSelectedSource;
      const def = LIVE_SOURCES.find((s) => s.id === sourceId) || LIVE_SOURCES[0];
      setLiveStates((prev) => ({
        ...prev,
        [sourceId]: {
          channels: prev[sourceId]?.channels ?? [],
          total: 0,
          checked: 0,
          syncing: true,
          error: undefined,
        },
      }));
      try {
        const directDefs: Record<
          string,
          { kind: 'm3u' | 'json'; urls: string[]; seedAsset?: string }
        > = {
          s1: {
            kind: 'm3u',
            urls: [
              'https://raw.githubusercontent.com/abusaeeidx/Mrgify-BDIX-IPTV/main/playlist.m3u',
            ],
          },
          s2: {
            kind: 'json',
            urls: ['https://raw.githubusercontent.com/priofytv/Priofy-Data/main/live_tv.json'],
            seedAsset: './assets/live_tv_seed.json',
          },
          s3: {
            kind: 'm3u',
            urls: [
              'https://iptv-org.github.io/iptv/countries/bd.m3u',
              'https://iptv-org.github.io/iptv/categories/sports.m3u',
            ],
          },
        };

        let kind: 'm3u' | 'json' = def.kind;
        let fromSeed = false;
        let payloads: string[] = [];

        if (isBackendAvailable()) {
          try {
            const res = await fetch(apiUrl(`/api/live/source/${encodeURIComponent(sourceId)}`));
            const parsed = await parseJsonSafely<{
              kind: 'm3u' | 'json';
              fromSeed: boolean;
              payloads: string[];
            }>(res);
            if (res.ok && parsed.ok && Array.isArray(parsed.data.payloads)) {
              kind = parsed.data.kind;
              fromSeed = parsed.data.fromSeed;
              payloads = parsed.data.payloads;
            } else if (!parsed.ok && parsed.isHtml) {
              markBackendOffline();
              setBackendAvailable(false);
            }
          } catch {
            // fall through to direct fetch
          }
        }

        if (payloads.length === 0) {
          const directDef = directDefs[sourceId];
          if (directDef) {
            kind = directDef.kind;
            for (const url of directDef.urls) {
              try {
                const r = await fetch(url);
                if (r.ok) {
                  const text = await r.text();
                  if (text.trim().length > 0) payloads.push(text);
                }
              } catch {
                // try next URL
              }
            }
            if (payloads.length === 0 && directDef.seedAsset) {
              try {
                const seedRes = await fetch(directDef.seedAsset);
                if (seedRes.ok) {
                  const text = await seedRes.text();
                  if (text.trim().length > 0) {
                    payloads.push(text);
                    fromSeed = true;
                  }
                }
              } catch {
                // ignore seed failure
              }
            }
          }
        }

        if (payloads.length === 0) {
          throw new Error('Could not download this source.');
        }

        const parsed: LiveChannel[] = [];
        for (const body of payloads) {
          if (kind === 'json') {
            parsed.push(...parseLiveJson(body, def.defaultGroup));
          } else {
            parsed.push(...parseM3u(body, def.defaultGroup));
          }
        }
        const unique = deduplicateChannels(parsed);
        setLiveStates((prev) => ({
          ...prev,
          [sourceId]: {
            channels: unique,
            total: unique.length,
            checked: unique.length,
            syncing: false,
            fromSeed,
            lastSync: Date.now(),
            error: unique.length === 0 ? 'No channels found in this source.' : undefined,
          },
        }));
      } catch (err) {
        const message = err instanceof Error ? err.message : 'Sync failed.';
        addLog(`Live TV (${sourceId}): ${message}`);
        setLiveStates((prev) => ({
          ...prev,
          [sourceId]: {
            channels: prev[sourceId]?.channels ?? [],
            total: 0,
            checked: 0,
            syncing: false,
            error: message,
          },
        }));
      }
    },
    [addLog, liveSelectedSource]
  );

  const selectLiveSource = useCallback(
    (id: string) => {
      setLiveSelectedSource(id);
      Storage.saveLiveSource(id);
      const state = liveStates[id];
      if (!state || (!state.syncing && state.channels.length === 0)) {
        void refreshLiveSource(id);
      }
    },
    [liveStates, refreshLiveSource]
  );

  const toggleLiveFavorite = useCallback((channelId: string) => {
    setLiveFavorites((prev) => {
      const next = prev.includes(channelId)
        ? prev.filter((id) => id !== channelId)
        : [channelId, ...prev];
      Storage.saveLiveFavorites(next);
      return next;
    });
  }, []);

  const addLiveRecent = useCallback((channelId: string) => {
    setLiveRecents((prev) => {
      const next = [channelId, ...prev.filter((id) => id !== channelId)].slice(0, 20);
      Storage.saveLiveRecents(next);
      return next;
    });
  }, []);

  // Downloads
  const saveDownloads = useCallback((updater: (prev: DownloadTask[]) => DownloadTask[]) => {
    setDownloads((prev) => {
      const next = updater(prev);
      Storage.saveDownloads(next);
      return next;
    });
  }, []);

  const setMaxConcurrentDownloads = useCallback((n: number) => {
    const clamped = Math.min(4, Math.max(1, n));
    setMaxConcurrentState(clamped);
    Storage.saveMaxConcurrent(clamped);
  }, []);

  const addDownload = useCallback(
    (opts: {
      url: string;
      title: string;
      posterUrl?: string;
      quality?: string;
      format?: string;
      sourceType?: DownloadSourceType;
      priority?: DownloadPriority;
      media?: MediaModel;
    }): DownloadTask => {
      const ext = opts.format?.toLowerCase() || (opts.url.includes('.m3u8') ? 'm3u8' : 'mp4');
      const safeTitle = opts.title.replace(/[^a-zA-Z0-9._-]+/g, '_').slice(0, 60) || 'media';
      const task: DownloadTask = {
        id: `dl_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
        url: opts.url,
        title: opts.title,
        fileName: `${safeTitle}.${ext}`,
        posterUrl: opts.posterUrl ?? opts.media?.posterUrl,
        totalBytes: 0,
        downloadedBytes: 0,
        speedBytesPerSec: 0,
        status: 'pending',
        priority: opts.priority ?? 'normal',
        sourceType: opts.sourceType ?? 'http',
        resumable: false,
        createdAt: new Date().toISOString(),
        quality: opts.quality,
        format: opts.format,
        mediaId: opts.media ? mediaUid(opts.media) : undefined,
        mediaType: opts.media?.type,
        seasonNumber: opts.media?.seasonNumber,
        episodeNumber: opts.media?.episodeNumber,
        subtitles: [],
      };
      saveDownloads((prev) => [task, ...prev]);
      showToast(`Queued download: ${opts.title}`);
      return task;
    },
    [saveDownloads, showToast]
  );

  const runBackgroundDownload = useCallback(
    async (task: DownloadTask) => {
      if (activeDownloadIdsRef.current.has(task.id)) return;
      activeDownloadIdsRef.current.add(task.id);
      const controller = new AbortController();
      abortControllersRef.current.set(task.id, controller);

      saveDownloads((prev) =>
        prev.map((t) =>
          t.id === task.id
            ? { ...t, status: 'downloading', error: undefined, speedBytesPerSec: 0 }
            : t
        )
      );

      const toLiveProxy = (rawUrl: string): string => {
        if (rawUrl.startsWith('/api/')) return apiUrl(rawUrl);
        return resolveProxyUrl(`/api/live/proxy?url=${encodeURIComponent(rawUrl)}`, rawUrl);
      };

      const unwrapOriginalUrl = (maybeProxied: string): string => {
        if (maybeProxied.includes('/api/live/proxy') || maybeProxied.includes('/api/bdix/stream')) {
          try {
            const qs = maybeProxied.includes('?')
              ? maybeProxied.slice(maybeProxied.indexOf('?') + 1)
              : '';
            const inner = new URLSearchParams(qs).get('url');
            if (inner) return inner;
          } catch {
            // keep original
          }
        }
        return maybeProxied;
      };

      let fetchUrl = task.url;
      if (fetchUrl.includes('/api/torrent/stream') && !fetchUrl.includes('download=1')) {
        fetchUrl = `${fetchUrl.startsWith('/') ? apiUrl(fetchUrl) : fetchUrl}&download=1`;
      } else if (/^https?:\/\//i.test(fetchUrl)) {
        const isHlsUrl = fetchUrl.toLowerCase().includes('.m3u8');
        fetchUrl = isHlsUrl
          ? toLiveProxy(fetchUrl)
          : resolveProxyUrl(`/api/bdix/stream?url=${encodeURIComponent(fetchUrl)}`, fetchUrl);
      }

      try {
        const res = await fetch(fetchUrl, { signal: controller.signal });
        if (!res.ok) {
          throw new Error(`HTTP ${res.status}`);
        }
        const totalHeader = Number(res.headers.get('content-length') || 0);
        const contentType = res.headers.get('content-type') || 'video/mp4';
        const isHlsPlaylist =
          task.url.toLowerCase().includes('.m3u8') || contentType.toLowerCase().includes('mpegurl');

        if (isHlsPlaylist) {
          let playlistUrl = unwrapOriginalUrl(task.url);
          let playlistText = await res.text();

          // If master playlist, pick the highest-bandwidth variant stream
          if (playlistText.includes('#EXT-X-STREAM-INF')) {
            const lines = playlistText.split(/\r?\n/).map((l) => l.trim());
            let bestBw = -1;
            let bestVariant = '';
            for (let i = 0; i < lines.length; i++) {
              if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
                const bwMatch = lines[i].match(/BANDWIDTH=(\d+)/i);
                const bw = bwMatch ? Number(bwMatch[1]) : 0;
                const nextLine = lines.slice(i + 1).find((l) => l && !l.startsWith('#'));
                if (nextLine && bw >= bestBw) {
                  bestBw = bw;
                  bestVariant = nextLine;
                }
              }
            }
            if (bestVariant) {
              playlistUrl = /^https?:\/\//i.test(bestVariant)
                ? bestVariant
                : new URL(bestVariant, playlistUrl).toString();
              const vRes = await fetch(toLiveProxy(playlistUrl), { signal: controller.signal });
              if (!vRes.ok) throw new Error(`HLS variant HTTP ${vRes.status}`);
              playlistText = await vRes.text();
            }
          }

          const segLines = playlistText
            .split(/\r?\n/)
            .map((l) => l.trim())
            .filter((l) => l && !l.startsWith('#'))
            .slice(0, 1800);

          if (segLines.length === 0) {
            throw new Error('No downloadable HLS segments found.');
          }

          const segChunks: Uint8Array[] = [];
          let received = 0;
          let lastTickTime = Date.now();
          let lastTickBytes = 0;

          for (let i = 0; i < segLines.length; i++) {
            if (controller.signal.aborted) return;
            const rawSeg = segLines[i];
            const absSeg = /^https?:\/\//i.test(rawSeg)
              ? rawSeg
              : new URL(rawSeg, playlistUrl).toString();
            const segRes = await fetch(toLiveProxy(absSeg), { signal: controller.signal });
            if (!segRes.ok) throw new Error(`Segment ${i + 1} HTTP ${segRes.status}`);
            const buf = new Uint8Array(await segRes.arrayBuffer());
            segChunks.push(buf);
            received += buf.byteLength;

            const now = Date.now();
            const elapsed = now - lastTickTime;
            if (elapsed >= 350 || i === segLines.length - 1) {
              const speed =
                elapsed > 0 ? Math.round(((received - lastTickBytes) / elapsed) * 1000) : 0;
              lastTickTime = now;
              lastTickBytes = received;
              const estTotal = Math.round((received / (i + 1)) * segLines.length);
              const snapshotReceived = received;
              saveDownloads((prev) =>
                prev.map((t) =>
                  t.id === task.id
                    ? {
                        ...t,
                        downloadedBytes: snapshotReceived,
                        totalBytes: Math.max(snapshotReceived, estTotal),
                        speedBytesPerSec: speed,
                      }
                    : t
                )
              );
            }
          }

          const blob = new Blob(segChunks as BlobPart[], { type: 'video/mp2t' });
          const offlineFileName = task.fileName.replace(/\.m3u8$/i, '.ts');
          await OfflineStore.put({
            id: task.id,
            blob,
            mimeType: 'video/mp2t',
            fileName: offlineFileName,
            size: blob.size,
            savedAt: Date.now(),
          });
          saveDownloads((prev) =>
            prev.map((t) =>
              t.id === task.id
                ? {
                    ...t,
                    fileName: offlineFileName,
                    status: 'completed',
                    downloadedBytes: blob.size,
                    totalBytes: blob.size,
                    speedBytesPerSec: 0,
                    completedAt: new Date().toISOString(),
                  }
                : t
            )
          );
          showToast(`Download ready offline: ${task.title}`);
          return;
        }

        if (!res.body) {
          const blob = await res.blob();
          await OfflineStore.put({
            id: task.id,
            blob,
            mimeType: blob.type || contentType,
            fileName: task.fileName,
            size: blob.size,
            savedAt: Date.now(),
          });
          saveDownloads((prev) =>
            prev.map((t) =>
              t.id === task.id
                ? {
                    ...t,
                    status: 'completed',
                    downloadedBytes: blob.size,
                    totalBytes: blob.size,
                    speedBytesPerSec: 0,
                    completedAt: new Date().toISOString(),
                  }
                : t
            )
          );
          showToast(`Download ready offline: ${task.title}`);
          return;
        }

        const reader = res.body.getReader();
        const chunks: Uint8Array[] = [];
        let received = 0;
        let lastTickTime = Date.now();
        let lastTickBytes = 0;

        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          if (value) {
            chunks.push(value);
            received += value.byteLength;
            const now = Date.now();
            const elapsed = now - lastTickTime;
            if (elapsed >= 350) {
              const speed = Math.round(((received - lastTickBytes) / elapsed) * 1000);
              lastTickTime = now;
              lastTickBytes = received;
              const snapshotReceived = received;
              const snapshotTotal = totalHeader > 0 ? totalHeader : snapshotReceived;
              saveDownloads((prev) =>
                prev.map((t) =>
                  t.id === task.id
                    ? {
                        ...t,
                        downloadedBytes: snapshotReceived,
                        totalBytes: Math.max(t.totalBytes, snapshotTotal),
                        speedBytesPerSec: speed,
                      }
                    : t
                )
              );
            }
          }
        }

        const blob = new Blob(chunks as BlobPart[], { type: contentType });
        await OfflineStore.put({
          id: task.id,
          blob,
          mimeType: contentType,
          fileName: task.fileName,
          size: blob.size,
          savedAt: Date.now(),
        });
        saveDownloads((prev) =>
          prev.map((t) =>
            t.id === task.id
              ? {
                  ...t,
                  status: 'completed',
                  downloadedBytes: blob.size,
                  totalBytes: blob.size,
                  speedBytesPerSec: 0,
                  completedAt: new Date().toISOString(),
                }
              : t
          )
        );
        showToast(`Download ready offline: ${task.title}`);
      } catch (err) {
        if (controller.signal.aborted) {
          return;
        }
        const message = err instanceof Error ? err.message : 'Download failed';
        addLog(`Download failed (${task.title}): ${message}`);
        saveDownloads((prev) =>
          prev.map((t) =>
            t.id === task.id ? { ...t, status: 'failed', error: message, speedBytesPerSec: 0 } : t
          )
        );
        showToast(`Download failed: ${task.title}`);
      } finally {
        activeDownloadIdsRef.current.delete(task.id);
        abortControllersRef.current.delete(task.id);
      }
    },
    [addLog, saveDownloads, showToast]
  );

  // Concurrency-limited background download scheduler
  useEffect(() => {
    const activeCount = activeDownloadIdsRef.current.size;
    const slots = maxConcurrentDownloads - activeCount;
    if (slots <= 0) return;

    const priorityRank: Record<DownloadPriority, number> = { high: 3, normal: 2, low: 1 };
    const candidates = downloads
      .filter((t) => t.status === 'pending' && !activeDownloadIdsRef.current.has(t.id))
      .sort((a, b) => priorityRank[b.priority] - priorityRank[a.priority]);

    for (const task of candidates.slice(0, slots)) {
      void runBackgroundDownload(task);
    }
  }, [downloads, maxConcurrentDownloads, runBackgroundDownload]);

  const pauseDownload = useCallback(
    (id: string) => {
      const ctrl = abortControllersRef.current.get(id);
      if (ctrl) ctrl.abort();
      saveDownloads((prev) =>
        prev.map((t) => (t.id === id ? { ...t, status: 'paused', speedBytesPerSec: 0 } : t))
      );
    },
    [saveDownloads]
  );

  const resumeDownload = useCallback(
    (id: string) => {
      saveDownloads((prev) =>
        prev.map((t) =>
          t.id === id ? { ...t, status: 'pending', error: undefined, speedBytesPerSec: 0 } : t
        )
      );
    },
    [saveDownloads]
  );

  const cancelDownload = useCallback(
    (id: string) => {
      const ctrl = abortControllersRef.current.get(id);
      if (ctrl) ctrl.abort();
      saveDownloads((prev) =>
        prev.map((t) => (t.id === id ? { ...t, status: 'cancelled', speedBytesPerSec: 0 } : t))
      );
    },
    [saveDownloads]
  );

  const removeDownload = useCallback(
    (id: string) => {
      const ctrl = abortControllersRef.current.get(id);
      if (ctrl) ctrl.abort();
      void OfflineStore.remove(id);
      saveDownloads((prev) => prev.filter((t) => t.id !== id));
    },
    [saveDownloads]
  );

  const setDownloadPriority = useCallback(
    (id: string, priority: DownloadPriority) => {
      saveDownloads((prev) => prev.map((t) => (t.id === id ? { ...t, priority } : t)));
    },
    [saveDownloads]
  );

  const retryAllFailedDownloads = useCallback(() => {
    saveDownloads((prev) =>
      prev.map((t) => (t.status === 'failed' ? { ...t, status: 'pending', error: undefined } : t))
    );
  }, [saveDownloads]);

  const clearDownloadHistory = useCallback(() => {
    saveDownloads((prev) => prev.filter((t) => t.status !== 'failed' && t.status !== 'cancelled'));
  }, [saveDownloads]);

  const playOfflineDownload = useCallback(
    async (task: DownloadTask) => {
      try {
        const record = await OfflineStore.get(task.id);
        if (!record) {
          showToast('Offline copy not found. Re-download to play offline.');
          return;
        }
        const blobUrl = URL.createObjectURL(record.blob);
        openDirectPlayer({
          url: blobUrl,
          title: `${task.title} (Offline)`,
          isLive: false,
          isEmbed: false,
        });
      } catch {
        showToast('Could not open offline file.');
      }
    },
    [openDirectPlayer, showToast]
  );

  // Torrents (browser-safe metadata queue; P2P streaming engine requires native runtime)
  const saveTorrents = useCallback((updater: (prev: TorrentStatus[]) => TorrentStatus[]) => {
    setTorrents((prev) => {
      const next = updater(prev);
      Storage.saveTorrents(next);
      return next;
    });
  }, []);

  const addTorrent = useCallback(
    (input: string, titleHint?: string): TorrentStatus => {
      const trimmed = input.trim();
      const dnMatch = trimmed.match(/[?&]dn=([^&]+)/i);
      const btihMatch = trimmed.match(/btih:([a-fA-F0-9]{40}|[a-zA-Z2-7]{32})/i);
      const decodedName = dnMatch
        ? decodeURIComponent(dnMatch[1].replace(/\+/g, ' '))
        : titleHint ||
          trimmed
            .split('/')
            .pop()
            ?.replace(/\.torrent.*$/i, '') ||
          'Torrent';
      const item: TorrentStatus = {
        id: Date.now(),
        name: decodedName,
        sourceInput: trimmed,
        stateLabel: 'Web engine unavailable (queued)',
        progress: 0,
        downloadRate: 0,
        uploadRate: 0,
        totalDone: 0,
        totalWanted: 0,
        peers: 0,
        seeds: 0,
        isPaused: true,
        isFinished: false,
        hasMetadata: false,
        infoHash: btihMatch?.[1]?.toLowerCase(),
        files: [],
      };
      saveTorrents((prev) => [item, ...prev]);
      showToast(`Saved torrent: ${decodedName}`);
      return item;
    },
    [saveTorrents, showToast]
  );

  const pauseTorrent = useCallback(
    (id: number) => {
      saveTorrents((prev) =>
        prev.map((t) => (t.id === id ? { ...t, isPaused: true, stateLabel: 'Paused' } : t))
      );
    },
    [saveTorrents]
  );

  const resumeTorrent = useCallback(
    (id: number) => {
      saveTorrents((prev) =>
        prev.map((t) =>
          t.id === id
            ? { ...t, isPaused: false, stateLabel: 'Requires native DartTorrentEngine' }
            : t
        )
      );
      showToast('Live P2P torrent streaming requires the desktop/mobile native build.');
    },
    [saveTorrents, showToast]
  );

  const removeTorrent = useCallback(
    (id: number) => {
      saveTorrents((prev) => prev.filter((t) => t.id !== id));
    },
    [saveTorrents]
  );

  const setTorrentFilePriority = useCallback(
    (id: number, fileIndex: number, priority: TorrentFilePriority) => {
      saveTorrents((prev) =>
        prev.map((t) =>
          t.id === id
            ? {
                ...t,
                files: t.files.map((f) => (f.index === fileIndex ? { ...f, priority } : f)),
              }
            : t
        )
      );
    },
    [saveTorrents]
  );

  const value = useMemo<AppContextValue>(
    () => ({
      appVersion,
      tmdbConfigured,
      backendAvailable,
      activeTab,
      setActiveTab,
      navigateBack,
      quickSearchOpen,
      setQuickSearchOpen,
      overlayStack,
      pushOverlay,
      popOverlay,
      clearOverlays,
      openDetails,
      openSourcePlayer,
      openDirectPlayer,
      toastMessage,
      showToast,
      logs,
      addLog,
      clearLogs,
      library,
      toggleFavorite,
      isFavorite,
      toggleWatchlist,
      isInWatchlist,
      recordPlayback,
      removeFromLibrary,
      bdixServers,
      bdixHealth,
      bdixChecking,
      bdixLastChecked,
      addBdixServer,
      addBdixServersBulk,
      removeBdixServer,
      toggleBdixServer,
      refreshBdixHealth,
      clearBdixCaches,
      liveSelectedSource,
      liveCategory,
      setLiveCategory,
      liveStates,
      liveFavorites,
      liveRecents,
      selectLiveSource,
      refreshLiveSource,
      toggleLiveFavorite,
      addLiveRecent,
      downloads,
      maxConcurrentDownloads,
      setMaxConcurrentDownloads,
      addDownload,
      pauseDownload,
      resumeDownload,
      cancelDownload,
      removeDownload,
      setDownloadPriority,
      retryAllFailedDownloads,
      clearDownloadHistory,
      playOfflineDownload,
      torrents,
      addTorrent,
      pauseTorrent,
      resumeTorrent,
      removeTorrent,
      setTorrentFilePriority,
    }),
    [
      appVersion,
      tmdbConfigured,
      backendAvailable,
      activeTab,
      setActiveTab,
      navigateBack,
      quickSearchOpen,
      setQuickSearchOpen,
      overlayStack,
      pushOverlay,
      popOverlay,
      clearOverlays,
      openDetails,
      openSourcePlayer,
      openDirectPlayer,
      toastMessage,
      showToast,
      logs,
      addLog,
      clearLogs,
      library,
      toggleFavorite,
      isFavorite,
      toggleWatchlist,
      isInWatchlist,
      recordPlayback,
      removeFromLibrary,
      bdixServers,
      bdixHealth,
      bdixChecking,
      bdixLastChecked,
      addBdixServer,
      addBdixServersBulk,
      removeBdixServer,
      toggleBdixServer,
      refreshBdixHealth,
      clearBdixCaches,
      liveSelectedSource,
      liveCategory,
      setLiveCategory,
      liveStates,
      liveFavorites,
      liveRecents,
      selectLiveSource,
      refreshLiveSource,
      toggleLiveFavorite,
      addLiveRecent,
      downloads,
      maxConcurrentDownloads,
      setMaxConcurrentDownloads,
      addDownload,
      pauseDownload,
      resumeDownload,
      cancelDownload,
      removeDownload,
      setDownloadPriority,
      retryAllFailedDownloads,
      clearDownloadHistory,
      playOfflineDownload,
      torrents,
      addTorrent,
      pauseTorrent,
      resumeTorrent,
      removeTorrent,
      setTorrentFilePriority,
    ]
  );

  return <AppContext.Provider value={value}>{children}</AppContext.Provider>;
}

export function useApp() {
  const ctx = useContext(AppContext);
  if (!ctx) throw new Error('useApp must be used inside AppProvider');
  return ctx;
}
