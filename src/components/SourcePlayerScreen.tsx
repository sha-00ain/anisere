import React, { useEffect, useMemo, useRef, useState } from 'react';
import Hls from 'hls.js';
import {
  ArrowLeft,
  Captions,
  Download,
  DownloadCloud,
  ExternalLink,
  Globe,
  HardDrive,
  Loader2,
  Play,
  PlayCircle,
  RefreshCw,
  Search,
  Shield,
  Sparkles,
  Volume2,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { setInAppPopupShield } from '../services/adGuard';
import { ExtractorApi, BdixApi, MediaApi, TorrentApi } from '../services/api';
import { getExtractSitesForType } from '../services/extractSites';
import { getProvidersForMedia } from '../services/sources';
import { Storage } from '../services/storage';
import {
  animeEpisodeMedia,
  baseTitle,
  tmdbEpisodeMedia,
  type AnimeEpisodeInfo,
  type MediaModel,
  type MediaRelation,
  type TmdbEpisode,
  type TmdbSeason,
} from '../types/media';
import type {
  BdixMatch,
  ExtractedStream,
  SourceProviderDef,
  SourceStream,
  TorrentLiveInfo,
  TorrentSearchResult,
} from '../types/models';
import { formatSpeed } from '../utils/format';
import { NetworkPoster } from './NetworkPoster';
import { DownloadOptionsModal } from './modals/DownloadOptionsModal';

interface SourcePlayerScreenProps {
  media: MediaModel;
  onBack: () => void;
}

type BrowseTab = 'seasons' | 'spinoffs' | 'specials';

export function SourcePlayerScreen({ media: initialMedia, onBack }: SourcePlayerScreenProps) {
  const { addDownload, recordPlayback, bdixServers, showToast, setActiveTab } = useApp();

  // Active media (can switch episode/season/spin-off/special in place without leaving player!)
  const [activeMedia, setActiveMedia] = useState<MediaModel>(initialMedia);
  const [fullMeta, setFullMeta] = useState<MediaModel>(initialMedia);

  // Provider + per-server Audio / Subtitles state
  const providers = useMemo(() => getProvidersForMedia(activeMedia), [activeMedia]);
  const instantProviders = useMemo(
    () => providers.filter((p) => p.instant && !p.manualOnly),
    [providers]
  );
  const websites = useMemo(() => providers.filter((p) => p.manualOnly), [providers]);

  const [selectedProviderId, setSelectedProviderId] = useState<string | null>(() => {
    const last = Storage.loadLastProvider();
    if (last && instantProviders.some((p) => p.id === last)) return last;
    return instantProviders[0]?.id ?? null;
  });

  // Per-server audio/sub state keyed by provider id
  const [audioByProvider, setAudioByProvider] = useState<Record<string, string>>({});
  const [subByProvider, setSubByProvider] = useState<Record<string, string>>({});

  // Ad-guard toggle (blocks popups & ad domains natively without breaking sandbox checks)
  const [adGuard, setAdGuard] = useState(true);
  const [reloadNonce, setReloadNonce] = useState(0);

  useEffect(() => {
    setInAppPopupShield(adGuard);
    return () => setInAppPopupShield(false);
  }, [adGuard]);

  // Active BDIX stream override (when user clicks a BDIX match to play directly inside the player)
  const [activeBdixMatch, setActiveBdixMatch] = useState<BdixMatch | null>(null);
  const [bdixMatches, setBdixMatches] = useState<BdixMatch[]>([]);
  const [bdixSearching, setBdixSearching] = useState(false);
  const [bdixSearched, setBdixSearched] = useState(false);
  const [bdixError, setBdixError] = useState<string | null>(null);

  // Active extracted stream (MovieBox / HindiLinks4u / CineJoy / MegaPlay / Custom scrapers)
  const [activeExtracted, setActiveExtracted] = useState<ExtractedStream | null>(null);
  const [extractedStreams, setExtractedStreams] = useState<ExtractedStream[]>([]);
  const [extracting, setExtracting] = useState(false);
  const [extractSearched, setExtractSearched] = useState(false);
  const [extractError, setExtractError] = useState<string | null>(null);
  const [extractChecked, setExtractChecked] = useState<string[]>([]);
  const [extractStatus, setExtractStatus] = useState<string | null>(null);
  const [extractNextIndex, setExtractNextIndex] = useState<number>(0);
  const [extractTotalSites, setExtractTotalSites] = useState<number>(0);
  const [extractDirCache, setExtractDirCache] = useState<
    Array<{ id: string; name: string; url: string; base: string }>
  >([]);
  const [selectedExtraSiteId, setSelectedExtraSiteId] = useState<string | null>(null);
  const extractAbortRef = useRef(false);

  // Quietly prefetch BestFreeStreaming directory once per media type so duplicate chips are hidden
  useEffect(() => {
    let active = true;
    ExtractorApi.bestFreeStreamingDirectory(activeMedia.type, false)
      .then((dir) => {
        if (!active) return;
        setExtractDirCache(dir.sites);
        setExtractTotalSites(dir.sites.length);
      })
      .catch(() => {
        // ignore; user can still click BestFreeStreaming.org or extra sites
      });
    return () => {
      active = false;
    };
  }, [activeMedia.type]);

  // Previous site chips minus any hostname already covered by BestFreeStreaming.org
  const extraExtractSites = useMemo(() => {
    const bfsHosts = new Set(
      extractDirCache
        .map((s) => {
          try {
            return new URL(s.url).hostname.replace(/^www\./, '').toLowerCase();
          } catch {
            return '';
          }
        })
        .filter(Boolean)
    );
    return getExtractSitesForType(activeMedia.type).filter((site) => {
      try {
        const host = new URL(site.url).hostname.replace(/^www\./, '').toLowerCase();
        return !bfsHosts.has(host);
      } catch {
        return true;
      }
    });
  }, [activeMedia.type, extractDirCache]);

  // Active Torrent stream override (zero-wait sequential WebTorrent streaming)
  const [activeTorrent, setActiveTorrent] = useState<TorrentSearchResult | null>(null);
  const [torrentResults, setTorrentResults] = useState<TorrentSearchResult[]>([]);
  const [torrentSearching, setTorrentSearching] = useState(false);
  const [torrentSearched, setTorrentSearched] = useState(false);
  const [torrentError, setTorrentError] = useState<string | null>(null);
  const [torrentLive, setTorrentLive] = useState<TorrentLiveInfo | null>(null);
  const [showDownloadModal, setShowDownloadModal] = useState(false);

  // In-player native HLS/HTML5 audio & subtitle tracks when playing a direct stream
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const hlsRef = useRef<Hls | null>(null);
  const [nativeAudioTracks, setNativeAudioTracks] = useState<Array<{ id: number; label: string }>>(
    []
  );
  const [nativeAudioId, setNativeAudioId] = useState(-1);
  const [nativeSubTracks, setNativeSubTracks] = useState<Array<{ id: number; label: string }>>([]);
  const [nativeSubId, setNativeSubId] = useState(-1);

  // Seasons / Spin-offs / Specials / Episodes
  const [browseTab, setBrowseTab] = useState<BrowseTab>('seasons');
  const [tmdbSeasons, setTmdbSeasons] = useState<TmdbSeason[]>([]);
  const [selectedSeasonNum, setSelectedSeasonNum] = useState<number>(
    initialMedia.seasonNumber ?? 1
  );
  const [tmdbEpisodesBySeason, setTmdbEpisodesBySeason] = useState<Record<number, TmdbEpisode[]>>(
    {}
  );
  const [loadingEpisodes, setLoadingEpisodes] = useState(false);
  const [animeEpisodeInfos, setAnimeEpisodeInfos] = useState<AnimeEpisodeInfo[]>([]);

  // Fetch full details (for relations/malId/episodeCount)
  useEffect(() => {
    let active = true;
    MediaApi.details({
      source: activeMedia.source,
      type: activeMedia.type,
      id: activeMedia.sourceId,
    })
      .then((meta) => {
        if (!active) return;
        setFullMeta(meta);
        if (meta.type === 'anime' && meta.malId) {
          MediaApi.animeEpisodes(meta.malId)
            .then((list) => {
              if (active) setAnimeEpisodeInfos(list);
            })
            .catch(() => {
              // fallback to numbered episodes
            });
        }
      })
      .catch(() => {
        // keep existing metadata
      });

    if (activeMedia.type === 'series' && activeMedia.source === 'tmdb') {
      MediaApi.tmdbSeasons(activeMedia.sourceId)
        .then((list) => {
          if (!active) return;
          setTmdbSeasons(list);
          const defaultSeason =
            activeMedia.seasonNumber ??
            list.find((s) => s.seasonNumber >= 1)?.seasonNumber ??
            list[0]?.seasonNumber ??
            1;
          setSelectedSeasonNum(defaultSeason);
        })
        .catch(() => {
          // ignore
        });
    }

    return () => {
      active = false;
    };
  }, [activeMedia.source, activeMedia.sourceId, activeMedia.type]);

  // Fetch TMDB episodes for selected season
  useEffect(() => {
    if (activeMedia.type !== 'series' || activeMedia.source !== 'tmdb') return;
    if (tmdbEpisodesBySeason[selectedSeasonNum]) return;
    let active = true;
    setLoadingEpisodes(true);
    MediaApi.tmdbEpisodes(activeMedia.sourceId, selectedSeasonNum)
      .then((eps) => {
        if (active) {
          setTmdbEpisodesBySeason((prev) => ({ ...prev, [selectedSeasonNum]: eps }));
        }
      })
      .catch(() => {
        // ignore
      })
      .finally(() => {
        if (active) setLoadingEpisodes(false);
      });
    return () => {
      active = false;
    };
  }, [
    activeMedia.source,
    activeMedia.sourceId,
    activeMedia.type,
    selectedSeasonNum,
    tmdbEpisodesBySeason,
  ]);

  // Keep selected provider valid when switching media types
  useEffect(() => {
    if (!selectedProviderId || !instantProviders.some((p) => p.id === selectedProviderId)) {
      setSelectedProviderId(instantProviders[0]?.id ?? null);
    }
  }, [instantProviders, selectedProviderId]);

  const selectedProvider: SourceProviderDef | null = useMemo(
    () => instantProviders.find((p) => p.id === selectedProviderId) ?? instantProviders[0] ?? null,
    [instantProviders, selectedProviderId]
  );

  const selectedAudio = selectedProvider
    ? (audioByProvider[selectedProvider.id] ?? (activeMedia.type === 'anime' ? 'sub' : 'default'))
    : 'default';
  const selectedSub = selectedProvider ? (subByProvider[selectedProvider.id] ?? 'off') : 'off';

  const currentStreams: SourceStream[] = useMemo(() => {
    if (!selectedProvider) return [];
    return selectedProvider.resolve(activeMedia, { audio: selectedAudio, subtitle: selectedSub });
  }, [selectedProvider, activeMedia, selectedAudio, selectedSub]);

  const activeStream: SourceStream | null = useMemo(() => {
    if (currentStreams.length === 0) return null;
    if (activeMedia.type === 'anime') {
      return currentStreams.find((s) => s.audio === selectedAudio) ?? currentStreams[0];
    }
    return currentStreams[0];
  }, [currentStreams, activeMedia.type, selectedAudio]);

  // Split anime audio options into SUB vs DUB groups (clearly naming English Dub, Hindi Dub, etc.)
  const animeAudioGroups = useMemo(() => {
    if (activeMedia.type !== 'anime') return { sub: [], dub: [] };
    const options = currentStreams.map((s) => ({
      code: s.audio || 'sub',
      label: s.audioLabel || s.audio || 'Default',
      mode: (s.audio || '').startsWith('dub') ? ('dub' as const) : ('sub' as const),
    }));
    return {
      sub: options.filter((o) => o.mode === 'sub'),
      dub: options.filter((o) => o.mode === 'dub'),
    };
  }, [activeMedia.type, currentStreams]);

  // Available audio & subtitle options scoped strictly to the currently selected server/provider
  const providerAudioList = useMemo(() => {
    if (activeBdixMatch)
      return nativeAudioTracks.map((t) => ({ code: String(t.id), label: t.label }));
    return activeStream?.audioOptions ?? selectedProvider?.supportsAudio ?? [];
  }, [activeBdixMatch, nativeAudioTracks, activeStream, selectedProvider]);

  const providerSubtitleList = useMemo(() => {
    if (activeBdixMatch) {
      return [
        { code: '-1', label: 'Off' },
        ...nativeSubTracks.map((t) => ({ code: String(t.id), label: t.label })),
      ];
    }
    return activeStream?.subtitleOptions ?? selectedProvider?.supportsSubtitles ?? [];
  }, [activeBdixMatch, nativeSubTracks, activeStream, selectedProvider]);

  const isDirectVideoMode = Boolean(
    activeTorrent || activeBdixMatch || (activeExtracted && activeExtracted.kind !== 'embed')
  );

  // Poll live peer / speed telemetry while streaming a torrent
  useEffect(() => {
    if (!activeTorrent) {
      setTorrentLive(null);
      return;
    }
    let active = true;
    const poll = () => {
      TorrentApi.status(activeTorrent.infoHash)
        .then((info) => {
          if (active) setTorrentLive(info);
        })
        .catch(() => {});
    };
    poll();
    const id = window.setInterval(poll, 2000);
    return () => {
      active = false;
      window.clearInterval(id);
    };
  }, [activeTorrent]);

  // Attach HLS / HTML5 video when playing a BDIX match, Torrent, OR extracted direct HLS/MP4 stream
  useEffect(() => {
    if (!isDirectVideoMode) return;
    const video = videoRef.current;
    if (!video) return;

    let proxiedUrl = '';
    let isHls = false;

    if (activeTorrent) {
      proxiedUrl = TorrentApi.streamUrl(activeTorrent.magnet, {
        season: activeMedia.seasonNumber,
        episode: activeMedia.episodeNumber,
      });
      isHls = false;
    } else {
      let rawUrl = '';
      let referer: string | undefined;
      if (activeBdixMatch) {
        rawUrl = activeBdixMatch.url;
        isHls = rawUrl.toLowerCase().includes('.m3u8');
      } else if (activeExtracted && activeExtracted.kind !== 'embed') {
        rawUrl = activeExtracted.url;
        referer = activeExtracted.referer;
        isHls = activeExtracted.kind === 'hls' || rawUrl.toLowerCase().includes('.m3u8');
      }
      if (!rawUrl) return;
      proxiedUrl = isHls
        ? ExtractorApi.liveProxyUrl(rawUrl, referer)
        : BdixApi.streamProxyUrl(rawUrl, referer);
    }

    let hls: Hls | null = null;
    setNativeAudioTracks([]);
    setNativeSubTracks([]);

    if (isHls && Hls.isSupported()) {
      hls = new Hls({
        enableWorker: true,
        lowLatencyMode: false,
        maxBufferLength: 40,
        fragLoadingMaxRetry: 8,
      });
      hlsRef.current = hls;
      hls.loadSource(proxiedUrl);
      hls.attachMedia(video);
      hls.on(Hls.Events.MANIFEST_PARSED, () => {
        setNativeAudioTracks(
          hls!.audioTracks.map((t, i) => ({ id: i, label: t.name || t.lang || `Audio ${i + 1}` }))
        );
        setNativeAudioId(hls!.audioTrack);
        setNativeSubTracks(
          hls!.subtitleTracks.map((t, i) => ({ id: i, label: t.name || t.lang || `Sub ${i + 1}` }))
        );
        setNativeSubId(hls!.subtitleTrack);
        video.play().catch(() => {});
      });
      hls.on(Hls.Events.AUDIO_TRACKS_UPDATED, () => {
        setNativeAudioTracks(
          hls!.audioTracks.map((t, i) => ({ id: i, label: t.name || t.lang || `Audio ${i + 1}` }))
        );
      });
      hls.on(Hls.Events.SUBTITLE_TRACKS_UPDATED, () => {
        setNativeSubTracks(
          hls!.subtitleTracks.map((t, i) => ({ id: i, label: t.name || t.lang || `Sub ${i + 1}` }))
        );
      });
    } else {
      video.src = proxiedUrl;
      video.play().catch(() => {});
    }

    const onTimeUpdate = () => {
      if (video.duration > 0) {
        recordPlayback(activeMedia, video.currentTime * 1000, video.duration * 1000);
      }
    };
    video.addEventListener('timeupdate', onTimeUpdate);

    return () => {
      video.removeEventListener('timeupdate', onTimeUpdate);
      hls?.destroy();
      hlsRef.current = null;
    };
  }, [
    isDirectVideoMode,
    activeTorrent,
    activeBdixMatch,
    activeExtracted,
    activeMedia,
    recordPlayback,
    reloadNonce,
  ]);

  const selectProvider = (p: SourceProviderDef) => {
    setActiveTorrent(null);
    setActiveBdixMatch(null);
    setActiveExtracted(null);
    setSelectedProviderId(p.id);
    Storage.saveLastProvider(p.id);
    recordPlayback(activeMedia, 1000, 100000);
  };

  const selectAudio = (code: string) => {
    if (activeBdixMatch) {
      const id = Number(code);
      setNativeAudioId(id);
      if (hlsRef.current) hlsRef.current.audioTrack = id;
      return;
    }
    if (!selectedProvider) return;
    setAudioByProvider((prev) => ({ ...prev, [selectedProvider.id]: code }));
    const label = providerAudioList.find((a) => a.code === code)?.label ?? code;
    showToast(`${selectedProvider.name} audio: ${label}`);
  };

  const selectSubtitle = (code: string) => {
    if (activeBdixMatch) {
      const id = Number(code);
      setNativeSubId(id);
      if (hlsRef.current) {
        hlsRef.current.subtitleTrack = id;
        hlsRef.current.subtitleDisplay = id >= 0;
      }
      return;
    }
    if (!selectedProvider) return;
    setSubByProvider((prev) => ({ ...prev, [selectedProvider.id]: code }));
    const label = providerSubtitleList.find((s) => s.code === code)?.label ?? code;
    showToast(`${selectedProvider.name} subtitle: ${label}`);
  };

  const searchBdix = async () => {
    const enabled = bdixServers.filter((s) => s.enabled);
    if (enabled.length === 0) {
      setBdixError('No enabled BDIX servers configured. Add servers from the BDIX tab.');
      setBdixSearched(true);
      return;
    }
    setBdixSearching(true);
    setBdixError(null);
    setBdixSearched(true);
    try {
      const res = await BdixApi.search({
        servers: enabled,
        title: baseTitle(fullMeta.title || activeMedia.title),
        altTitles: fullMeta.altTitles,
        year: fullMeta.year,
        type: activeMedia.type,
        season: activeMedia.seasonNumber,
        episode: activeMedia.episodeNumber,
      });
      setBdixMatches(res.matches);
      if (res.matches.length === 0) {
        setBdixError(
          `No matches found across ${res.searchedServers} enabled server${res.searchedServers === 1 ? '' : 's'}.`
        );
      }
    } catch (err) {
      setBdixError(err instanceof Error ? err.message : 'BDIX search failed.');
    } finally {
      setBdixSearching(false);
    }
  };

  const stopExtractor = () => {
    extractAbortRef.current = true;
    setExtracting(false);
    setSelectedExtraSiteId(null);
    setExtractStatus('Stopped.');
  };

  const runExtraSiteExtractor = async (site: { id: string; name: string; url: string }) => {
    extractAbortRef.current = false;
    setExtracting(true);
    setSelectedExtraSiteId(site.id);
    setExtractSearched(true);
    setExtractError(null);
    setExtractStatus(`Checking ${site.name}...`);
    try {
      const res = await ExtractorApi.extract({
        title: baseTitle(fullMeta.title || activeMedia.title),
        altTitles: fullMeta.altTitles,
        year: fullMeta.year,
        type: activeMedia.type,
        tmdbId: activeMedia.source === 'tmdb' ? activeMedia.sourceId : undefined,
        anilistId: activeMedia.source === 'anilist' ? activeMedia.sourceId : undefined,
        malId: fullMeta.malId,
        season: activeMedia.seasonNumber ?? 1,
        episode: activeMedia.episodeNumber ?? 1,
        mode: 'registry',
        siteIds: [site.id],
      });
      setExtractChecked(res.checkedProviders);
      setExtractedStreams(res.streams);
      if (res.streams.length === 0) {
        setExtractStatus(null);
        setExtractError(
          `No direct streams found on ${site.name}. Try BestFreeStreaming.org, another site chip, BDIX, or Torrent.`
        );
      } else {
        const directFirst = res.streams.find((s) => s.kind !== 'embed');
        if (directFirst) {
          setActiveTorrent(null);
          setActiveBdixMatch(null);
          setActiveExtracted(directFirst);
          setExtractStatus(`Playing direct stream from ${directFirst.provider}`);
          showToast(`Playing from ${directFirst.provider}`);
        } else {
          setExtractStatus(
            `Found ${res.streams.length} stream${res.streams.length === 1 ? '' : 's'} from ${site.name}`
          );
          showToast(`Found stream from ${site.name}`);
        }
      }
    } catch (err) {
      setExtractStatus(null);
      setExtractError(err instanceof Error ? err.message : `Failed to scrape ${site.name}.`);
    } finally {
      setExtracting(false);
      setSelectedExtraSiteId(null);
    }
  };

  const runBestFreeStreamingExtractor = async (continueFromNext = false) => {
    extractAbortRef.current = false;
    setSelectedExtraSiteId(null);
    setExtracting(true);
    setExtractSearched(true);
    setExtractError(null);
    if (!continueFromNext) {
      setExtractedStreams([]);
      setExtractChecked([]);
      setExtractNextIndex(0);
    }

    try {
      let sites = extractDirCache;
      if (!continueFromNext || sites.length === 0) {
        setExtractStatus('Fetching latest links from BestFreeStreaming.org...');
        const dir = await ExtractorApi.bestFreeStreamingDirectory(
          activeMedia.type,
          !continueFromNext
        );
        sites = dir.sites;
        setExtractDirCache(sites);
        setExtractTotalSites(sites.length);
      }

      if (sites.length === 0) {
        setExtractError('Could not load any streaming sites from BestFreeStreaming.org.');
        return;
      }

      const startIdx = continueFromNext ? extractNextIndex : 0;
      const batchLimit = Math.min(sites.length, startIdx + 15);
      const checkedLocal: string[] = continueFromNext ? [...extractChecked] : [];
      const foundLocal: ExtractedStream[] = continueFromNext ? [...extractedStreams] : [];
      let autoPlayed = false;

      for (let i = startIdx; i < batchLimit; i++) {
        if (extractAbortRef.current) break;
        const site = sites[i];
        setExtractStatus(`Checking ${i + 1}/${sites.length}: ${site.name}...`);
        checkedLocal.push(site.name);
        setExtractChecked([...checkedLocal]);
        setExtractNextIndex(i + 1);

        try {
          const res = await ExtractorApi.extractSite(site, {
            title: baseTitle(fullMeta.title || activeMedia.title),
            year: fullMeta.year,
            type: activeMedia.type,
            tmdbId: activeMedia.source === 'tmdb' ? activeMedia.sourceId : undefined,
            anilistId: activeMedia.source === 'anilist' ? activeMedia.sourceId : undefined,
            malId: fullMeta.malId,
            season: activeMedia.seasonNumber ?? 1,
            episode: activeMedia.episodeNumber ?? 1,
          });
          if (extractAbortRef.current) break;

          if (res.streams.length > 0) {
            for (const s of res.streams) {
              if (!foundLocal.some((x) => x.url === s.url)) {
                foundLocal.push(s);
              }
            }
            setExtractedStreams([...foundLocal].sort((a, b) => b.score - a.score));

            const direct = res.streams.find((s) => s.kind !== 'embed');
            if (direct) {
              setActiveTorrent(null);
              setActiveBdixMatch(null);
              setActiveExtracted(direct);
              setExtractStatus(`Playing direct stream from ${site.name} (#${i + 1})`);
              showToast(`Playing from ${site.name} (BestFreeStreaming #${i + 1})`);
              autoPlayed = true;
              break;
            }
          }
        } catch {
          // continue sequentially to next mirror
        }
      }

      if (!autoPlayed && !extractAbortRef.current) {
        if (foundLocal.length > 0) {
          const best = [...foundLocal].sort((a, b) => b.score - a.score)[0];
          setActiveTorrent(null);
          setActiveBdixMatch(null);
          setActiveExtracted(best);
          setExtractStatus(`Loaded stream from ${best.provider}.`);
          showToast(`Playing from ${best.provider}`);
        } else {
          setExtractStatus(null);
          setExtractError(
            `No playable stream found in sites ${startIdx + 1}–${batchLimit} of ${sites.length}. Tap "Scan next mirrors" or try BDIX/Torrent.`
          );
        }
      }
    } catch (err) {
      setExtractStatus(null);
      setExtractError(err instanceof Error ? err.message : 'BestFreeStreaming extraction failed.');
    } finally {
      setExtracting(false);
    }
  };

  const searchTorrents = async () => {
    setTorrentSearching(true);
    setTorrentSearched(true);
    setTorrentError(null);
    try {
      const list = await TorrentApi.search({
        title: baseTitle(fullMeta.title || activeMedia.title),
        altTitles: fullMeta.altTitles,
        year: fullMeta.year,
        type: activeMedia.type,
        season: activeMedia.seasonNumber,
        episode: activeMedia.episodeNumber,
      });
      setTorrentResults(list);
      if (list.length === 0) {
        setTorrentError('No seeded torrents found. Try another provider or BDIX.');
      }
    } catch (err) {
      setTorrentError(err instanceof Error ? err.message : 'Torrent search failed.');
    } finally {
      setTorrentSearching(false);
    }
  };

  const switchMedia = (next: MediaModel) => {
    setActiveTorrent(null);
    setActiveBdixMatch(null);
    setActiveExtracted(null);
    setActiveMedia(next);
    setBdixSearched(false);
    setBdixMatches([]);
    setExtractSearched(false);
    setExtractedStreams([]);
    setExtractError(null);
    setTorrentSearched(false);
    setTorrentResults([]);
    setTorrentError(null);
    recordPlayback(next, 1000, 100000);
  };

  const activeDownloadUrl = activeTorrent
    ? TorrentApi.streamUrl(activeTorrent.magnet, {
        season: activeMedia.seasonNumber,
        episode: activeMedia.episodeNumber,
      })
    : activeBdixMatch
      ? BdixApi.streamProxyUrl(activeBdixMatch.url)
      : activeExtracted
        ? activeExtracted.kind === 'hls'
          ? ExtractorApi.liveProxyUrl(activeExtracted.url, activeExtracted.referer)
          : activeExtracted.kind === 'mp4'
            ? BdixApi.streamProxyUrl(activeExtracted.url, activeExtracted.referer)
            : activeExtracted.url
        : (activeStream?.url ?? '');

  // Group relations for Anime (or TMDB seasons/specials for series)
  const relations: MediaRelation[] = fullMeta.relations ?? [];
  const animeSeasons = relations.filter((r) => r.kind === 'season');
  const animeSpinoffs = relations.filter((r) => r.kind === 'spinoff');
  const animeSpecials = relations.filter((r) => r.kind === 'special');

  const tmdbRegularSeasons = tmdbSeasons.filter((s) => s.seasonNumber >= 1);
  const tmdbSpecialSeasons = tmdbSeasons.filter((s) => s.seasonNumber === 0);
  const activeTmdbEpisodes = tmdbEpisodesBySeason[selectedSeasonNum] ?? [];

  const totalAnimeEps = Math.min(
    200,
    Math.max(1, fullMeta.episodeCount ?? animeEpisodeInfos.length ?? 12)
  );
  const currentEpisodeNum = activeMedia.episodeNumber ?? 1;

  return (
    <div className="flex min-h-screen flex-col bg-[#090B10] text-[#F4F5F7]">
      {/* Header */}
      <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[#2A3342]/70 bg-[#090B10] px-4 py-3">
        <div className="flex min-w-0 items-center gap-3">
          <button
            type="button"
            onClick={onBack}
            aria-label="Back"
            className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg hover:bg-[#1C2330]"
          >
            <ArrowLeft className="h-5 w-5" />
          </button>
          <div className="min-w-0">
            <h1 className="truncate text-sm font-bold sm:text-base">{activeMedia.title}</h1>
            <div className="truncate text-[11px] text-[#9AA4B2]">
              {activeTorrent
                ? `Torrent (${activeTorrent.source}) · ${torrentLive?.numPeers ?? 0} peers · ${formatSpeed(torrentLive?.downloadSpeed ?? 0)}${torrentLive?.ready ? ` · ${Math.round((torrentLive.progress ?? 0) * 100)}%` : ' · Connecting...'}`
                : activeBdixMatch
                  ? `BDIX • ${activeBdixMatch.serverName}`
                  : activeExtracted
                    ? activeExtracted.label
                    : (activeStream?.label ?? 'Select a server below')}
            </div>
          </div>
        </div>

        <div className="flex shrink-0 items-center gap-1.5">
          {!isDirectVideoMode && (
            <button
              type="button"
              onClick={() => setAdGuard((v) => !v)}
              title="Blocks popup windows and top-level ad redirects on compatible embeds"
              className={`inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-semibold ${
                adGuard
                  ? 'border-emerald-500/40 bg-emerald-500/15 text-emerald-300'
                  : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2]'
              }`}
            >
              <Shield className="h-3.5 w-3.5" />
              <span className="hidden sm:inline">Ad-Guard</span> {adGuard ? 'On' : 'Off'}
            </button>
          )}
          <button
            type="button"
            onClick={() => setReloadNonce((n) => n + 1)}
            title="Reload player"
            className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342] bg-[#141821] hover:bg-[#1C2330]"
          >
            <RefreshCw className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={() => {
              if (isDirectVideoMode && activeDownloadUrl) {
                const lower = activeDownloadUrl.toLowerCase();
                addDownload({
                  url: activeDownloadUrl,
                  title: activeMedia.title,
                  posterUrl: activeMedia.posterUrl,
                  quality: activeTorrent?.quality || activeExtracted?.quality,
                  sourceType: activeTorrent ? 'torrent' : activeBdixMatch ? 'bdix' : 'http',
                  format: lower.includes('.m3u8') ? 'm3u8' : lower.includes('.mkv') ? 'mkv' : 'mp4',
                  media: activeMedia,
                });
              } else {
                setShowDownloadModal(true);
              }
            }}
            title="Download currently playing stream in background"
            className="inline-flex shrink-0 items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547] hover:bg-[#1C2330]"
          >
            <Download className="h-3.5 w-3.5 text-[#FFB547]" />
            <span className="hidden sm:inline">Download</span>
          </button>
          {(activeTorrent || activeBdixMatch?.url || activeExtracted?.url || activeStream?.url) && (
            <a
              href={activeDownloadUrl || activeStream?.url}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex shrink-0 items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              <ExternalLink className="h-3.5 w-3.5" />
              <span className="hidden sm:inline">Open</span>
            </a>
          )}
        </div>
      </header>

      {/* Player Viewport */}
      <div className="relative aspect-video w-full bg-black lg:max-h-[68vh]">
        {isDirectVideoMode ? (
          <video
            key={`${activeTorrent?.infoHash || activeBdixMatch?.url || activeExtracted?.url}-${reloadNonce}`}
            ref={videoRef}
            controls
            playsInline
            crossOrigin="anonymous"
            className="h-full w-full bg-black"
          />
        ) : activeExtracted?.kind === 'embed' ? (
          <iframe
            key={`${activeExtracted.url}-${reloadNonce}`}
            src={activeExtracted.url}
            title={activeExtracted.label}
            allow="autoplay; fullscreen; encrypted-media; picture-in-picture"
            allowFullScreen
<<<<<<< HEAD
            referrerPolicy="origin"
=======
            referrerPolicy="no-referrer"
            sandbox={
              adGuard ? 'allow-scripts allow-same-origin allow-presentation allow-forms' : undefined
            }
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
            className="h-full w-full border-0"
          />
        ) : activeStream ? (
          <iframe
            key={`${activeStream.url}-${reloadNonce}`}
            src={activeStream.url}
            title={activeStream.label}
            allow="autoplay; fullscreen; encrypted-media; picture-in-picture"
            allowFullScreen
            referrerPolicy="origin"
            className="h-full w-full border-0"
          />
        ) : (
          <div className="flex h-full flex-col items-center justify-center gap-2 px-6 text-center text-sm text-[#9AA4B2]">
            <PlayCircle className="h-10 w-10 text-[#2A3342]" />
            <p>
              No instant embed matches {activeMedia.source.toUpperCase()}. Use the BDIX search below
              to play directly from your ISP servers.
            </p>
          </div>
        )}
      </div>

      {/* In-Player Server-Wise Audio & Subtitle Control Bar */}
      <div className="border-b border-[#2A3342]/70 bg-[#141821] px-4 py-2.5">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-3 text-xs">
          <div className="flex flex-wrap items-center gap-4">
            {providerAudioList.length > 0 && (
              <div className="flex items-center gap-2">
                <Volume2 className="h-4 w-4 text-[#E5484D]" />
                <span className="font-semibold text-[#9AA4B2]">Audio</span>
                <select
                  value={activeBdixMatch ? String(nativeAudioId) : selectedAudio}
                  onChange={(e) => selectAudio(e.target.value)}
                  className="rounded-lg border border-[#2A3342] bg-[#090B10] px-2.5 py-1 text-xs font-semibold text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
                >
                  {providerAudioList.map((a) => (
                    <option key={a.code} value={a.code}>
                      {a.label}
                    </option>
                  ))}
                </select>
              </div>
            )}

            {providerSubtitleList.length > 0 && (
              <div className="flex items-center gap-2">
                <Captions className="h-4 w-4 text-[#FFB547]" />
                <span className="font-semibold text-[#9AA4B2]">Subtitles</span>
                <select
                  value={activeBdixMatch ? String(nativeSubId) : selectedSub}
                  onChange={(e) => selectSubtitle(e.target.value)}
                  className="rounded-lg border border-[#2A3342] bg-[#090B10] px-2.5 py-1 text-xs font-semibold text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
                >
                  {providerSubtitleList.map((s) => (
                    <option key={s.code} value={s.code}>
                      {s.label}
                    </option>
                  ))}
                </select>
              </div>
            )}
          </div>

          <span className="text-[11px] text-[#9AA4B2]">
            {activeTorrent
              ? `Torrent stream · ${torrentLive?.fileName || 'Selecting best video...'}`
              : activeBdixMatch
                ? 'Tracks from BDIX stream'
                : `Server: ${selectedProvider?.name ?? 'None'}${adGuard ? ' · Ad-Guard on' : ''}`}
          </span>
        </div>
      </div>

      {/* Controls Stack Below Player */}
      <div className="mx-auto w-full max-w-6xl space-y-6 px-4 py-5 sm:px-6">
        {/* 1. Provider List */}
        <section className="space-y-3">
          <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
            <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
              <PlayCircle className="h-4 w-4" />
              PROVIDERS
            </div>
            <div className="flex flex-wrap gap-2">
              {instantProviders.map((p) => {
                const active =
                  !activeTorrent &&
                  !activeBdixMatch &&
                  !activeExtracted &&
                  p.id === selectedProvider?.id;
                return (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => selectProvider(p)}
                    className={`rounded-xl border px-3.5 py-2 text-xs font-bold transition-colors ${
                      active
                        ? 'border-[#E5484D] bg-[#E5484D] text-white'
                        : 'border-[#2A3342] bg-[#1C2330] text-[#F4F5F7] hover:border-[#9AA4B2]'
                    }`}
                  >
                    {p.name}
                  </button>
                );
              })}
            </div>
          </div>

          {/* 2. Anime SUB / DUB selector right beneath providers (English Dub / Hindi Dub listed separately) */}
          {activeMedia.type === 'anime' &&
            (animeAudioGroups.sub.length > 0 || animeAudioGroups.dub.length > 0) && (
              <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
                <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
                  <Volume2 className="h-4 w-4" />
                  SUB / DUB
                </div>
                <div className="flex flex-wrap gap-2">
                  {animeAudioGroups.sub.map((opt) => {
                    const active = !activeBdixMatch && selectedAudio === opt.code;
                    return (
                      <button
                        key={opt.code}
                        type="button"
                        onClick={() => selectAudio(opt.code)}
                        className={`rounded-xl border px-3.5 py-2 text-xs font-bold transition-colors ${
                          active
                            ? 'border-[#FFB547] bg-[#FFB547]/20 text-[#FFB547]'
                            : 'border-[#2A3342] bg-[#141821] text-[#F4F5F7] hover:border-[#9AA4B2]'
                        }`}
                      >
                        SUB · {opt.label}
                      </button>
                    );
                  })}
                  {animeAudioGroups.dub.map((opt) => {
                    const active = !activeBdixMatch && selectedAudio === opt.code;
                    return (
                      <button
                        key={opt.code}
                        type="button"
                        onClick={() => selectAudio(opt.code)}
                        className={`rounded-xl border px-3.5 py-2 text-xs font-bold transition-colors ${
                          active
                            ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#E5484D]'
                            : 'border-[#2A3342] bg-[#141821] text-[#F4F5F7] hover:border-[#9AA4B2]'
                        }`}
                      >
                        DUB · {opt.label}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

          {/* 3. Dedicated BDIX Option directly beneath provider list */}
          <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
            <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
              <HardDrive className="h-4 w-4" />
              BDIX
            </div>
            <div className="min-w-0 flex-1 space-y-2.5">
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => void searchBdix()}
                  disabled={bdixSearching}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3.5 py-2 text-xs font-bold text-[#F4F5F7] hover:border-[#E5484D] hover:bg-[#1C2330] disabled:opacity-60"
                >
                  {bdixSearching ? (
                    <Loader2 className="h-3.5 w-3.5 animate-spin text-[#E5484D]" />
                  ) : (
                    <Search className="h-3.5 w-3.5 text-[#E5484D]" />
                  )}
                  {bdixSearching ? 'Searching nested BDIX folders...' : 'Find & play on BDIX'}
                </button>
                <button
                  type="button"
                  onClick={() => setActiveTab('bdix')}
                  className="rounded-xl border border-[#2A3342] px-3 py-2 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
                >
                  Manage servers ({bdixServers.filter((s) => s.enabled).length})
                </button>
              </div>

              {bdixError && <p className="text-xs text-[#9AA4B2]">{bdixError}</p>}

              {bdixSearched && bdixMatches.length > 0 && (
                <div className="grid gap-2 sm:grid-cols-2">
                  {bdixMatches.map((m) => {
                    const playingThis = activeBdixMatch?.url === m.url;
                    return (
                      <button
                        key={m.url}
                        type="button"
                        onClick={() => {
                          setActiveTorrent(null);
                          setActiveExtracted(null);
                          setActiveBdixMatch(m);
                          showToast(`Playing from ${m.serverName}`);
                        }}
                        className={`flex items-center justify-between gap-3 rounded-xl border px-3.5 py-2.5 text-left transition-colors ${
                          playingThis
                            ? 'border-[#E5484D] bg-[#E5484D]/15'
                            : 'border-[#2A3342] bg-[#141821] hover:border-[#9AA4B2]'
                        }`}
                      >
                        <div className="min-w-0 flex-1">
                          <div className="truncate text-xs font-bold text-[#F4F5F7]">{m.title}</div>
                          <div className="mt-0.5 truncate text-[11px] text-[#9AA4B2]">
                            {m.serverName} · {m.pathLabel}
                          </div>
                        </div>
                        <span className="inline-flex shrink-0 items-center gap-1 rounded-lg bg-[#E5484D] px-2 py-1 text-[10px] font-bold text-white">
                          <Play className="h-3 w-3 fill-current" />
                          {playingThis ? 'Playing' : 'Play'}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </div>

          {/* 4. BestFreeStreaming.org Sequential Top-to-Bottom Extractor */}
          <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
            <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
              <Sparkles className="h-4 w-4 text-[#FFB547]" />
              EXTRACT
            </div>
            <div className="min-w-0 flex-1 space-y-2.5">
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => void runBestFreeStreamingExtractor(false)}
                  disabled={extracting}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-[#FFB547]/60 bg-[#FFB547]/15 px-3.5 py-2 text-xs font-bold text-[#FFB547] transition-colors hover:bg-[#FFB547]/25 disabled:opacity-60"
                >
                  {extracting ? (
                    <Loader2 className="h-3.5 w-3.5 animate-spin" />
                  ) : (
                    <Sparkles className="h-3.5 w-3.5" />
                  )}
                  BestFreeStreaming.org
                </button>

                {extracting && (
                  <button
                    type="button"
                    onClick={stopExtractor}
                    className="rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-2 text-xs font-semibold text-[#9AA4B2] hover:text-[#F4F5F7]"
                  >
                    Stop
                  </button>
                )}

                {!extracting && extractSearched && extractNextIndex < extractTotalSites && (
                  <button
                    type="button"
                    onClick={() => void runBestFreeStreamingExtractor(true)}
                    className="rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-2 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547]/60"
                  >
                    Scan next mirrors ({extractNextIndex + 1}–
                    {Math.min(extractTotalSites, extractNextIndex + 15)} of {extractTotalSites})
                  </button>
                )}
              </div>

              {extractStatus && (
                <p className="text-[11px] font-medium text-[#FFB547]">{extractStatus}</p>
              )}

              {extractChecked.length > 0 && !extracting && (
                <p className="text-[11px] text-[#9AA4B2]">
                  Checked sequentially: {extractChecked.join(' → ')}
                </p>
              )}

              {extraExtractSites.length > 0 && (
                <div className="flex max-h-32 flex-wrap gap-1.5 overflow-y-auto pr-1">
                  {extraExtractSites.map((site) => {
                    const isCheckingThis = extracting && selectedExtraSiteId === site.id;
                    return (
                      <button
                        key={site.id}
                        type="button"
                        disabled={extracting}
                        onClick={() => void runExtraSiteExtractor(site)}
                        title={site.url}
                        className={`inline-flex items-center gap-1 rounded-lg border px-2.5 py-1.5 text-[11px] font-semibold transition-colors disabled:opacity-60 ${
                          isCheckingThis
                            ? 'border-[#FFB547] bg-[#FFB547]/20 text-[#FFB547]'
                            : 'border-[#2A3342] bg-[#141821] text-[#D1D5DB] hover:border-[#9AA4B2] hover:bg-[#1C2330] hover:text-white'
                        }`}
                      >
                        {isCheckingThis && <Loader2 className="h-3 w-3 animate-spin" />}
                        {site.name}
                      </button>
                    );
                  })}
                </div>
              )}

              {extractError && <p className="text-xs text-[#9AA4B2]">{extractError}</p>}

              {extractSearched && extractedStreams.length > 0 && (
                <div className="grid gap-2 sm:grid-cols-2">
                  {extractedStreams.map((s) => {
                    const playingThis = activeExtracted?.url === s.url;
                    return (
                      <button
                        key={s.id}
                        type="button"
                        onClick={() => {
                          setActiveTorrent(null);
                          setActiveBdixMatch(null);
                          setActiveExtracted(s);
                          showToast(`Playing ${s.label}`);
                        }}
                        className={`flex items-center justify-between gap-3 rounded-xl border px-3.5 py-2.5 text-left transition-colors ${
                          playingThis
                            ? 'border-[#FFB547] bg-[#FFB547]/15'
                            : 'border-[#2A3342] bg-[#141821] hover:border-[#9AA4B2]'
                        }`}
                      >
                        <div className="min-w-0 flex-1">
                          <div className="truncate text-xs font-bold text-[#F4F5F7]">{s.label}</div>
                          <div className="mt-0.5 truncate text-[11px] text-[#9AA4B2]">
                            {s.kind === 'embed' ? 'Clean extracted embed' : 'Direct ad-free stream'}
                            {s.audio ? ` · ${s.audio}` : ''}
                            {s.subtitles?.length ? ` · ${s.subtitles.length} subs` : ''}
                          </div>
                        </div>
                        <span
                          className={`inline-flex shrink-0 items-center gap-1 rounded-lg px-2 py-1 text-[10px] font-bold text-white ${
                            s.kind === 'embed' ? 'bg-[#1C2330]' : 'bg-emerald-600'
                          }`}
                        >
                          <Play className="h-3 w-3 fill-current" />
                          {playingThis ? 'Playing' : 'Play'}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </div>

          {/* 5. Torrent Search & Zero-Wait Sequential Stream (directly beneath EXTRACT) */}
          <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
            <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
              <DownloadCloud className="h-4 w-4 text-sky-400" />
              TORRENT
            </div>
            <div className="min-w-0 flex-1 space-y-2.5">
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => void searchTorrents()}
                  disabled={torrentSearching}
                  className="inline-flex items-center gap-1.5 rounded-xl border border-sky-500/50 bg-sky-500/15 px-3.5 py-2 text-xs font-bold text-sky-300 hover:bg-sky-500/25 disabled:opacity-60"
                >
                  {torrentSearching ? (
                    <Loader2 className="h-3.5 w-3.5 animate-spin" />
                  ) : (
                    <DownloadCloud className="h-3.5 w-3.5" />
                  )}
                  {torrentSearching ? 'Searching seeded torrents...' : 'Find & stream torrent'}
                </button>
                {activeTorrent && (
                  <span className="text-[11px] text-sky-300 tabular-nums">
                    {torrentLive?.numPeers ?? 0} peers ·{' '}
                    {formatSpeed(torrentLive?.downloadSpeed ?? 0)}
                    {torrentLive?.ready
                      ? ` · ${Math.round((torrentLive.progress ?? 0) * 100)}% buffered`
                      : ' · Connecting...'}
                  </span>
                )}
              </div>

              {torrentError && <p className="text-xs text-[#9AA4B2]">{torrentError}</p>}

              {torrentSearched && torrentResults.length > 0 && (
                <div className="grid gap-2 sm:grid-cols-2">
                  {torrentResults.map((r) => {
                    const playingThis = activeTorrent?.infoHash === r.infoHash;
                    return (
                      <button
                        key={r.id}
                        type="button"
                        onClick={() => {
                          setActiveBdixMatch(null);
                          setActiveExtracted(null);
                          setActiveTorrent(r);
                          showToast(`Streaming from ${r.source} (${r.seeds} seeds)`);
                        }}
                        className={`flex items-center justify-between gap-3 rounded-xl border px-3.5 py-2.5 text-left transition-colors ${
                          playingThis
                            ? 'border-sky-400 bg-sky-500/15'
                            : 'border-[#2A3342] bg-[#141821] hover:border-[#9AA4B2]'
                        }`}
                      >
                        <div className="min-w-0 flex-1">
                          <div className="truncate text-xs font-bold text-[#F4F5F7]">{r.title}</div>
                          <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-[11px] text-[#9AA4B2] tabular-nums">
                            <span className="text-sky-300">{r.source}</span>
                            {r.quality && <span>· {r.quality}</span>}
                            <span>· {r.sizeLabel}</span>
                            <span className="text-emerald-400">· {r.seeds} seeds</span>
                          </div>
                        </div>
                        <span className="inline-flex shrink-0 items-center gap-1 rounded-lg bg-sky-500 px-2 py-1 text-[10px] font-bold text-slate-950">
                          <Play className="h-3 w-3 fill-current" />
                          {playingThis ? 'Playing' : 'Stream'}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </div>

          {websites.length > 0 && (
            <div className="flex flex-col gap-2 sm:flex-row sm:items-start">
              <div className="flex w-28 shrink-0 items-center gap-1.5 pt-2 text-xs font-bold tracking-wider text-[#9AA4B2]">
                <Globe className="h-4 w-4" />
                WEBSITES
              </div>
              <div className="flex flex-wrap gap-2">
                {websites.map((p) => {
                  const url = p.resolve(activeMedia)[0]?.url;
                  return (
                    <a
                      key={p.id}
                      href={url}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#1C2330] px-3.5 py-2 text-xs font-bold text-[#F4F5F7] hover:border-[#9AA4B2]"
                    >
                      {p.name}
                      <ExternalLink className="h-3 w-3 text-[#9AA4B2]" />
                    </a>
                  );
                })}
              </div>
            </div>
          )}
        </section>

        {/* 4. Seasons / Spin-offs / Specials Tabs */}
        {(activeMedia.type === 'anime' || activeMedia.type === 'series') && (
          <section className="space-y-4 border-t border-[#2A3342]/70 pt-5">
            <div className="flex flex-wrap gap-2">
              <button
                type="button"
                onClick={() => setBrowseTab('seasons')}
                className={`rounded-xl border px-4 py-2 text-xs font-bold transition-colors ${
                  browseTab === 'seasons'
                    ? 'border-[#E5484D] bg-[#E5484D] text-white'
                    : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2] hover:text-[#F4F5F7]'
                }`}
              >
                Seasons (
                {activeMedia.type === 'anime' ? animeSeasons.length + 1 : tmdbRegularSeasons.length}
                )
              </button>
              <button
                type="button"
                onClick={() => setBrowseTab('spinoffs')}
                className={`rounded-xl border px-4 py-2 text-xs font-bold transition-colors ${
                  browseTab === 'spinoffs'
                    ? 'border-[#E5484D] bg-[#E5484D] text-white'
                    : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2] hover:text-[#F4F5F7]'
                }`}
              >
                Spin-offs ({animeSpinoffs.length})
              </button>
              <button
                type="button"
                onClick={() => setBrowseTab('specials')}
                className={`rounded-xl border px-4 py-2 text-xs font-bold transition-colors ${
                  browseTab === 'specials'
                    ? 'border-[#E5484D] bg-[#E5484D] text-white'
                    : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2] hover:text-[#F4F5F7]'
                }`}
              >
                Specials (
                {activeMedia.type === 'anime' ? animeSpecials.length : tmdbSpecialSeasons.length})
              </button>
            </div>

            {/* Season selector cards/chips */}
            {browseTab === 'seasons' &&
              activeMedia.type === 'series' &&
              tmdbRegularSeasons.length > 0 && (
                <div className="flex flex-wrap gap-2">
                  {tmdbRegularSeasons.map((s) => {
                    const active = selectedSeasonNum === s.seasonNumber;
                    return (
                      <button
                        key={s.id}
                        type="button"
                        onClick={() => setSelectedSeasonNum(s.seasonNumber)}
                        className={`rounded-xl border px-3.5 py-2 text-xs font-bold tabular-nums transition-colors ${
                          active
                            ? 'border-[#FFB547] bg-[#FFB547]/15 text-[#FFB547]'
                            : 'border-[#2A3342] bg-[#141821] text-[#F4F5F7] hover:border-[#9AA4B2]'
                        }`}
                      >
                        {s.name} · {s.episodeCount} ep
                      </button>
                    );
                  })}
                </div>
              )}

            {browseTab === 'specials' &&
              activeMedia.type === 'series' &&
              tmdbSpecialSeasons.length > 0 && (
                <div className="flex flex-wrap gap-2">
                  {tmdbSpecialSeasons.map((s) => (
                    <button
                      key={s.id}
                      type="button"
                      onClick={() => setSelectedSeasonNum(s.seasonNumber)}
                      className={`rounded-xl border px-3.5 py-2 text-xs font-bold tabular-nums ${
                        selectedSeasonNum === s.seasonNumber
                          ? 'border-[#FFB547] bg-[#FFB547]/15 text-[#FFB547]'
                          : 'border-[#2A3342] bg-[#141821] text-[#F4F5F7]'
                      }`}
                    >
                      {s.name} · {s.episodeCount} ep
                    </button>
                  ))}
                </div>
              )}

            {activeMedia.type === 'anime' && browseTab === 'seasons' && animeSeasons.length > 0 && (
              <div className="flex gap-3 overflow-x-auto pb-2">
                {animeSeasons.map((rel) => (
                  <button
                    key={`${rel.relationType}-${rel.media.sourceId}`}
                    type="button"
                    onClick={() => switchMedia(animeEpisodeMedia(rel.media, 1))}
                    className="group w-36 shrink-0 overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821] text-left transition-colors hover:border-[#E5484D]"
                  >
                    <div className="h-24 w-full bg-[#090B10]">
                      <NetworkPoster url={rel.media.posterUrl} alt={rel.media.title} />
                    </div>
                    <div className="p-2.5">
                      <div className="text-[10px] font-bold uppercase text-[#FFB547]">
                        {rel.label}
                      </div>
                      <div className="mt-0.5 line-clamp-2 text-xs font-semibold text-[#F4F5F7]">
                        {rel.media.title}
                      </div>
                    </div>
                  </button>
                ))}
              </div>
            )}

            {browseTab === 'spinoffs' &&
              (animeSpinoffs.length === 0 ? (
                <p className="text-xs text-[#9AA4B2]">No spin-offs listed for this title.</p>
              ) : (
                <div className="flex gap-3 overflow-x-auto pb-2">
                  {animeSpinoffs.map((rel) => (
                    <button
                      key={`${rel.relationType}-${rel.media.sourceId}`}
                      type="button"
                      onClick={() => switchMedia(animeEpisodeMedia(rel.media, 1))}
                      className="w-36 shrink-0 overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821] text-left transition-colors hover:border-[#E5484D]"
                    >
                      <div className="h-24 w-full bg-[#090B10]">
                        <NetworkPoster url={rel.media.posterUrl} alt={rel.media.title} />
                      </div>
                      <div className="p-2.5">
                        <div className="text-[10px] font-bold uppercase text-[#FFB547]">
                          {rel.label}
                        </div>
                        <div className="mt-0.5 line-clamp-2 text-xs font-semibold text-[#F4F5F7]">
                          {rel.media.title}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              ))}

            {browseTab === 'specials' &&
              activeMedia.type === 'anime' &&
              (animeSpecials.length === 0 ? (
                <p className="text-xs text-[#9AA4B2]">No specials, OVAs, or movies listed.</p>
              ) : (
                <div className="flex gap-3 overflow-x-auto pb-2">
                  {animeSpecials.map((rel) => (
                    <button
                      key={`${rel.relationType}-${rel.media.sourceId}`}
                      type="button"
                      onClick={() => switchMedia(animeEpisodeMedia(rel.media, 1))}
                      className="w-36 shrink-0 overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821] text-left transition-colors hover:border-[#E5484D]"
                    >
                      <div className="h-24 w-full bg-[#090B10]">
                        <NetworkPoster url={rel.media.posterUrl} alt={rel.media.title} />
                      </div>
                      <div className="p-2.5">
                        <div className="text-[10px] font-bold uppercase text-[#FFB547]">
                          {rel.label}
                        </div>
                        <div className="mt-0.5 line-clamp-2 text-xs font-semibold text-[#F4F5F7]">
                          {rel.media.title}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              ))}

            {/* 5. Selected Season Episode List (current episode clearly highlighted!) */}
            <div className="space-y-3 pt-2">
              <div className="flex items-center justify-between">
                <h2 className="text-sm font-bold text-[#F4F5F7]">
                  {activeMedia.type === 'series'
                    ? `${tmdbSeasons.find((s) => s.seasonNumber === selectedSeasonNum)?.name ?? `Season ${selectedSeasonNum}`} Episodes`
                    : 'Episodes'}
                </h2>
                <span className="text-xs text-[#9AA4B2] tabular-nums">
                  Watching EP {currentEpisodeNum}
                </span>
              </div>

              {activeMedia.type === 'series' && activeMedia.source === 'tmdb' ? (
                loadingEpisodes ? (
                  <div className="flex items-center gap-2 py-6 text-xs text-[#9AA4B2]">
                    <Loader2 className="h-4 w-4 animate-spin" />
                    Loading episodes...
                  </div>
                ) : (
                  <div className="grid gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
                    {activeTmdbEpisodes.map((ep) => {
                      const isCurrent =
                        (activeMedia.seasonNumber ?? 1) === selectedSeasonNum &&
                        currentEpisodeNum === ep.episodeNumber;
                      return (
                        <button
                          key={ep.id}
                          type="button"
                          onClick={() =>
                            switchMedia(
                              tmdbEpisodeMedia(fullMeta, {
                                season: selectedSeasonNum,
                                episode: ep.episodeNumber,
                                episodeName: ep.name,
                                overview: ep.overview,
                                still: ep.stillUrl,
                              })
                            )
                          }
                          className={`flex items-center gap-3 rounded-xl border p-2.5 text-left transition-all ${
                            isCurrent
                              ? 'border-[#E5484D] bg-[#E5484D]/15 ring-1 ring-[#E5484D]'
                              : 'border-[#2A3342] bg-[#141821] hover:border-[#9AA4B2]'
                          }`}
                        >
                          <div className="h-14 w-24 shrink-0 overflow-hidden rounded-lg bg-[#090B10]">
                            <NetworkPoster url={ep.stillUrl} alt={ep.name} />
                          </div>
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center gap-1.5">
                              <span
                                className={`text-[11px] font-bold tabular-nums ${
                                  isCurrent ? 'text-[#E5484D]' : 'text-[#9AA4B2]'
                                }`}
                              >
                                E{String(ep.episodeNumber).padStart(2, '0')}
                              </span>
                              {isCurrent && (
                                <span className="rounded bg-[#E5484D] px-1.5 py-0.5 text-[9px] font-bold uppercase text-white">
                                  Playing
                                </span>
                              )}
                            </div>
                            <div className="mt-0.5 line-clamp-1 text-xs font-semibold text-[#F4F5F7]">
                              {ep.name}
                            </div>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                )
              ) : (
                <div className="grid grid-cols-3 gap-2 sm:grid-cols-5 md:grid-cols-6 lg:grid-cols-8">
                  {Array.from({ length: totalAnimeEps }, (_, i) => i + 1).map((epNum) => {
                    const info = animeEpisodeInfos.find((x) => x.number === epNum);
                    const isCurrent = currentEpisodeNum === epNum;
                    return (
                      <button
                        key={epNum}
                        type="button"
                        onClick={() => switchMedia(animeEpisodeMedia(fullMeta, epNum, info?.title))}
                        title={info?.title || `Episode ${epNum}`}
                        className={`flex flex-col items-start rounded-xl border px-3 py-2 text-left transition-all ${
                          isCurrent
                            ? 'border-[#E5484D] bg-[#E5484D] text-white shadow-lg ring-1 ring-[#E5484D]'
                            : 'border-[#2A3342] bg-[#141821] text-[#F4F5F7] hover:border-[#E5484D] hover:bg-[#1C2330]'
                        }`}
                      >
                        <div className="flex w-full items-center justify-between gap-1">
                          <span className="text-xs font-bold tabular-nums">EP {epNum}</span>
                          {isCurrent && <Play className="h-3 w-3 fill-current" />}
                        </div>
                        {info?.title && (
                          <span
                            className={`mt-0.5 line-clamp-1 w-full text-[10px] ${
                              isCurrent ? 'text-white/85' : 'text-[#9AA4B2]'
                            }`}
                          >
                            {info.title}
                          </span>
                        )}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </section>
        )}

        <p className="text-xs text-[#9AA4B2]">
          Ad-Guard blocks popup windows and redirects on compatible embeds; toggle it off if a
          server refuses to load. Third-party players may still display internal ads due to browser
          cross-origin isolation.
        </p>
      </div>
      {showDownloadModal && (
        <DownloadOptionsModal
          media={activeMedia}
          initialUrl={activeDownloadUrl}
          initialQuality={activeTorrent?.quality || activeExtracted?.quality || '1080p'}
          onClose={() => setShowDownloadModal(false)}
        />
      )}
    </div>
  );
}
