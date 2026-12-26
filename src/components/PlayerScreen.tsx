import React, { useCallback, useEffect, useRef, useState } from 'react';
import Hls from 'hls.js';
import {
  AlertTriangle,
  ArrowLeft,
  Captions,
  Copy,
  Download,
  ExternalLink,
  Info,
  Pause,
  Play,
  RefreshCw,
  Shield,
  SlidersHorizontal,
  Volume2,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { TorrentApi } from '../services/api';
import { setInAppPopupShield } from '../services/adGuard';
import { apiUrl, isBackendAvailable, resolveProxyUrl } from '../services/apiBase';
import type { MediaModel } from '../types/media';
import type { PlaybackRequest, TorrentLiveInfo } from '../types/models';
import { formatSpeed } from '../utils/format';
import { DownloadOptionsModal } from './modals/DownloadOptionsModal';

interface PlayerScreenProps {
  source: PlaybackRequest;
  onBack: () => void;
}

interface TrackItem {
  id: number;
  label: string;
  lang?: string;
}

function buildProxyUrl(url: string, headers?: Record<string, string>, isBdix?: boolean): string {
  if (isBdix) {
    return resolveProxyUrl(`/api/bdix/stream?url=${encodeURIComponent(url)}`, url);
  }
  const params = new URLSearchParams({ url });
  if (headers?.Referer) params.set('referer', headers.Referer);
  if (headers?.['User-Agent']) params.set('ua', headers['User-Agent']);
  return resolveProxyUrl(`/api/live/proxy?${params.toString()}`, url);
}

export function PlayerScreen({ source, onBack }: PlayerScreenProps) {
  const { addDownload, recordPlayback, showToast, addLog } = useApp();
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const hlsRef = useRef<Hls | null>(null);
  const retryCountRef = useRef(0);
  const reconnectTimerRef = useRef<number | null>(null);

  const isAlreadyProxied =
    source.url.startsWith('/api/') || source.url.includes('/api/torrent/stream');
  const isHttpOnHttps =
    typeof window !== 'undefined' &&
    window.location.protocol === 'https:' &&
    source.url.startsWith('http://');

  const [useRelay, setUseRelay] = useState<boolean>(
    isBackendAvailable() && !source.isEmbed && !isAlreadyProxied && isHttpOnHttps
  );
  const [reloadNonce, setReloadNonce] = useState(0);
  const [statusNote, setStatusNote] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [playing, setPlaying] = useState(false);
  const [showInfo, setShowInfo] = useState(false);
  const [showDownloadModal, setShowDownloadModal] = useState(false);
  const [playerLogs, setPlayerLogs] = useState<string[]>([]);
  const [adGuard, setAdGuard] = useState(true);
  const [torrentLive, setTorrentLive] = useState<TorrentLiveInfo | null>(null);

  useEffect(() => {
    setInAppPopupShield(adGuard);
    return () => setInAppPopupShield(false);
  }, [adGuard]);

  const [audioTracks, setAudioTracks] = useState<TrackItem[]>([]);
  const [activeAudio, setActiveAudio] = useState<number>(-1);
  const [subtitleTracks, setSubtitleTracks] = useState<TrackItem[]>([]);
  const [activeSubtitle, setActiveSubtitle] = useState<number>(-1);
  const [qualityLevels, setQualityLevels] = useState<TrackItem[]>([]);
  const [activeQuality, setActiveQuality] = useState<number>(-1);

  const torrentHash = (() => {
    if (!source.url.includes('/api/torrent/stream')) return null;
    try {
      const qs = source.url.includes('?') ? source.url.slice(source.url.indexOf('?') + 1) : '';
      const magnet = new URLSearchParams(qs).get('magnet') || '';
      const m = magnet.match(/xt=urn:btih:([a-zA-Z0-9]{32,40})/i);
      return m ? m[1].toLowerCase() : null;
    } catch {
      return null;
    }
  })();

  useEffect(() => {
    if (!torrentHash) {
      setTorrentLive(null);
      return;
    }
    let active = true;
    const poll = () => {
      TorrentApi.status(torrentHash)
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
  }, [torrentHash]);

  const fallbackMedia: MediaModel = source.media ?? {
    source: 'tmdb',
    type: 'movie',
    sourceId: 0,
    title: source.title,
    altTitles: [],
    overview: '',
    rating: 0,
    genres: [],
  };

  const pushLog = useCallback((line: string) => {
    setPlayerLogs((prev) => [
      ...prev.slice(-60),
      `[${new Date().toISOString().slice(11, 19)}] ${line}`,
    ]);
  }, []);

  const resolvedSourceUrl = source.url.startsWith('/api/') ? apiUrl(source.url) : source.url;
  const activeUrl =
    source.isEmbed || isAlreadyProxied || !useRelay || !isBackendAvailable()
      ? resolvedSourceUrl
      : buildProxyUrl(
          source.url,
          source.headers,
          !source.isLive && source.url.startsWith('http://')
        );

  const syncTracks = useCallback((hls: Hls | null, video: HTMLVideoElement | null) => {
    if (hls) {
      setAudioTracks(
        hls.audioTracks.map((t, i) => ({
          id: i,
          label: t.name || t.lang || `Audio ${i + 1}`,
          lang: t.lang,
        }))
      );
      setActiveAudio(hls.audioTrack);

      setSubtitleTracks(
        hls.subtitleTracks.map((t, i) => ({
          id: i,
          label: t.name || t.lang || `Sub ${i + 1}`,
          lang: t.lang,
        }))
      );
      setActiveSubtitle(hls.subtitleTrack);

      setQualityLevels(
        hls.levels.map((lvl, i) => ({
          id: i,
          label: lvl.height ? `${lvl.height}p` : `${Math.round((lvl.bitrate || 0) / 1000)} kbps`,
        }))
      );
      setActiveQuality(hls.currentLevel);
    } else if (video) {
      const textList: TrackItem[] = [];
      for (let i = 0; i < video.textTracks.length; i++) {
        const t = video.textTracks[i];
        textList.push({ id: i, label: t.label || t.language || `Sub ${i + 1}`, lang: t.language });
      }
      setSubtitleTracks(textList);
    }
  }, []);

  useEffect(() => {
    if (source.isEmbed) return;
    const video = videoRef.current;
    if (!video) return;

    setError(null);
    setStatusNote(useRelay ? 'Connected via relay proxy' : null);
    setAudioTracks([]);
    setSubtitleTracks([]);
    setQualityLevels([]);
    retryCountRef.current = 0;

    if (reconnectTimerRef.current) {
      window.clearTimeout(reconnectTimerRef.current);
      reconnectTimerRef.current = null;
    }

    pushLog(`Opening stream${useRelay ? ' (relay proxy)' : ''}: ${source.url}`);

    const lowerUrl = source.url.toLowerCase();
    const isHls = lowerUrl.includes('.m3u8') || lowerUrl.includes('/live/proxy');
    let hls: Hls | null = null;
    let disposed = false;

    const triggerFallbackRelay = (reason: string) => {
      if (disposed || isAlreadyProxied || useRelay) return false;
      pushLog(`Switching to relay proxy (${reason})...`);
      setStatusNote('Auto-switching to stable relay proxy...');
      setUseRelay(true);
      return true;
    };

    if (isHls && Hls.isSupported()) {
      hls = new Hls({
        enableWorker: true,
        // Disable low-latency mode on live IPTV CDNs (prevents TCP keepalive drop loops like AynaOTT)
        lowLatencyMode: false,
        backBufferLength: source.isLive ? 30 : 90,
        maxBufferLength: source.isLive ? 35 : 45,
        maxMaxBufferLength: source.isLive ? 60 : 90,
        liveSyncDurationCount: 4,
        liveMaxLatencyDurationCount: 14,
        liveBackBufferLength: 20,
        maxLiveSyncPlaybackRate: 1.2,
        manifestLoadingTimeOut: 15000,
        manifestLoadingMaxRetry: 8,
        manifestLoadingRetryDelay: 700,
        manifestLoadingMaxRetryTimeout: 8000,
        levelLoadingTimeOut: 15000,
        levelLoadingMaxRetry: 8,
        levelLoadingRetryDelay: 700,
        fragLoadingTimeOut: 18000,
        fragLoadingMaxRetry: 10,
        fragLoadingRetryDelay: 700,
        fragLoadingMaxRetryTimeout: 8000,
        nudgeMaxRetry: 6,
        xhrSetup: (xhr) => {
          xhr.withCredentials = false;
        },
      });
      hlsRef.current = hls;
      hls.loadSource(activeUrl);
      hls.attachMedia(video);

      hls.on(Hls.Events.MANIFEST_PARSED, () => {
        if (disposed) return;
        pushLog(
          `Manifest ready (${hls?.levels.length ?? 0} video, ${hls?.audioTracks.length ?? 0} audio tracks).`
        );
        setError(null);
        setStatusNote(useRelay ? 'Playing via stable relay' : null);
        syncTracks(hls, video);
        video.play().catch(() => {
          pushLog('Autoplay blocked; press Play to start.');
        });
      });

      hls.on(Hls.Events.AUDIO_TRACKS_UPDATED, () => syncTracks(hls, video));
      hls.on(Hls.Events.SUBTITLE_TRACKS_UPDATED, () => syncTracks(hls, video));
      hls.on(Hls.Events.LEVEL_SWITCHED, () => syncTracks(hls, video));
      hls.on(Hls.Events.FRAG_LOADED, () => {
        if (retryCountRef.current > 0) {
          retryCountRef.current = 0;
          setError(null);
          setStatusNote(useRelay ? 'Playing via stable relay' : null);
        }
      });

      hls.on(Hls.Events.ERROR, (_evt, data) => {
        if (disposed) return;
        pushLog(`HLS ${data.fatal ? 'FATAL' : 'warn'}: ${data.type} / ${data.details}`);

        if (!data.fatal) {
          if (data.details === Hls.ErrorDetails.BUFFER_STALLED_ERROR) {
            setStatusNote('Rebuffering...');
          }
          return;
        }

        if (data.type === Hls.ErrorTypes.NETWORK_ERROR) {
          retryCountRef.current += 1;
          if (!useRelay && !isAlreadyProxied && retryCountRef.current >= 1) {
            if (triggerFallbackRelay(data.details)) return;
          }
          if (retryCountRef.current <= 5) {
            const waitMs = Math.min(4000, 600 * retryCountRef.current);
            setStatusNote(`Connection interrupted. Reconnecting (${retryCountRef.current}/5)...`);
            reconnectTimerRef.current = window.setTimeout(() => {
              if (!disposed && hlsRef.current) {
                hlsRef.current.startLoad();
              }
            }, waitMs);
            return;
          }
          const msg = `Connection dropped (${data.details}). Click Reconnect or toggle Relay Proxy.`;
          setError(msg);
          addLog(`Player: ${data.details} (${source.title})`);
          return;
        }

        if (data.type === Hls.ErrorTypes.MEDIA_ERROR) {
          retryCountRef.current += 1;
          if (retryCountRef.current <= 3) {
            setStatusNote('Recovering video decoder...');
            hls?.recoverMediaError();
            return;
          }
          if (retryCountRef.current === 4) {
            hls?.swapAudioCodec();
            hls?.recoverMediaError();
            return;
          }
        }

        setError(`Playback stopped (${data.details}). Try Reconnect or Relay Proxy.`);
        addLog(`Player: ${data.details} (${source.title})`);
      });
    } else {
      video.src = activeUrl;
      video.play().catch(() => {
        pushLog('Autoplay blocked; press Play to start.');
      });
    }

    const onPlay = () => {
      setPlaying(true);
      setError(null);
    };
    const onPause = () => setPlaying(false);
    const onWaiting = () => setStatusNote('Buffering...');
    const onPlaying = () => setStatusNote(useRelay ? 'Playing via stable relay' : null);
    const onLoadedMeta = () => syncTracks(hls, video);
    const onErr = () => {
      if (triggerFallbackRelay('media error')) return;
      const msg =
        'Playback failed. The stream may be offline, require Relay Proxy, or use an unsupported codec.';
      setError(msg);
      pushLog(msg);
    };
    const onTimeUpdate = () => {
      if (source.media && !source.isLive && video.duration > 0) {
        recordPlayback(source.media, video.currentTime * 1000, video.duration * 1000);
      }
    };

    video.addEventListener('play', onPlay);
    video.addEventListener('pause', onPause);
    video.addEventListener('waiting', onWaiting);
    video.addEventListener('playing', onPlaying);
    video.addEventListener('loadedmetadata', onLoadedMeta);
    video.addEventListener('error', onErr);
    video.addEventListener('timeupdate', onTimeUpdate);

    return () => {
      disposed = true;
      if (reconnectTimerRef.current) {
        window.clearTimeout(reconnectTimerRef.current);
      }
      video.removeEventListener('play', onPlay);
      video.removeEventListener('pause', onPause);
      video.removeEventListener('waiting', onWaiting);
      video.removeEventListener('playing', onPlaying);
      video.removeEventListener('loadedmetadata', onLoadedMeta);
      video.removeEventListener('error', onErr);
      video.removeEventListener('timeupdate', onTimeUpdate);
      hls?.destroy();
      hlsRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeUrl, source.isEmbed, reloadNonce]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (source.isEmbed) return;
      const video = videoRef.current;
      if (!video) return;
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;
      if (e.code === 'Space') {
        e.preventDefault();
        if (video.paused) void video.play();
        else video.pause();
      } else if (e.code === 'ArrowLeft') {
        e.preventDefault();
        video.currentTime = Math.max(0, video.currentTime - 5);
      } else if (e.code === 'ArrowRight') {
        e.preventDefault();
        video.currentTime = Math.min(video.duration || Infinity, video.currentTime + 5);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [source.isEmbed]);

  const handleAudioChange = (trackId: number) => {
    setActiveAudio(trackId);
    if (hlsRef.current) {
      hlsRef.current.audioTrack = trackId;
    }
    const label = audioTracks.find((t) => t.id === trackId)?.label;
    if (label) showToast(`Audio: ${label}`);
  };

  const handleSubtitleChange = (trackId: number) => {
    setActiveSubtitle(trackId);
    if (hlsRef.current) {
      hlsRef.current.subtitleTrack = trackId;
      hlsRef.current.subtitleDisplay = trackId >= 0;
    } else if (videoRef.current) {
      for (let i = 0; i < videoRef.current.textTracks.length; i++) {
        videoRef.current.textTracks[i].mode = i === trackId ? 'showing' : 'disabled';
      }
    }
  };

  const handleQualityChange = (levelId: number) => {
    setActiveQuality(levelId);
    if (hlsRef.current) {
      hlsRef.current.currentLevel = levelId;
    }
  };

  const copyInfo = async () => {
    const text = `Title: ${source.title}\nURL: ${source.url}\nRelay: ${useRelay ? 'ON' : 'OFF'}\n\n${playerLogs.join('\n')}`;
    try {
      await navigator.clipboard.writeText(text);
      showToast('Diagnostics copied.');
    } catch {
      showToast('Could not copy to clipboard.');
    }
  };

  return (
    <div className="flex h-full min-h-screen flex-col bg-black text-[#F4F5F7]">
      <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[#2A3342]/60 bg-[#090B10] px-4 py-3">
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
            <h1 className="truncate text-sm font-bold sm:text-base">{source.title}</h1>
            <div className="flex flex-wrap items-center gap-2 text-[11px]">
              {source.isLive && <span className="font-semibold text-[#E5484D]">LIVE</span>}
              {torrentHash && (
                <span className="text-sky-300 tabular-nums">
                  Torrent · {torrentLive?.numPeers ?? 0} peers ·{' '}
                  {formatSpeed(torrentLive?.downloadSpeed ?? 0)}
                  {torrentLive?.ready
                    ? ` · ${Math.round((torrentLive.progress ?? 0) * 100)}% buffered`
                    : ' · Connecting...'}
                </span>
              )}
              {statusNote && <span className="text-[#9AA4B2]">{statusNote}</span>}
            </div>
          </div>
        </div>

        <div className="flex shrink-0 flex-wrap items-center gap-1.5">
          {source.isEmbed && (
            <button
              type="button"
              onClick={() => setAdGuard((v) => !v)}
              className={`inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-semibold ${
                adGuard
                  ? 'border-emerald-500/40 bg-emerald-500/15 text-emerald-300'
                  : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2]'
              }`}
              title="Blocks popup ads and redirects inside compatible embeds"
            >
              <Shield className="h-3.5 w-3.5" />
              Ad-Guard {adGuard ? 'On' : 'Off'}
            </button>
          )}

          {!source.isEmbed && !isAlreadyProxied && (
            <button
              type="button"
              onClick={() => setUseRelay((v) => !v)}
              className={`inline-flex items-center gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs font-semibold ${
                useRelay
                  ? 'border-emerald-500/40 bg-emerald-500/15 text-emerald-300'
                  : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2]'
              }`}
              title="Relay HLS through server with Connection: close to stop mid-stream drops"
            >
              <Shield className="h-3.5 w-3.5" />
              Relay {useRelay ? 'On' : 'Off'}
            </button>
          )}

          {!source.isEmbed && (
            <>
              <button
                type="button"
                onClick={() => {
                  setError(null);
                  setReloadNonce((n) => n + 1);
                }}
                title="Reconnect stream"
                className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
              >
                <RefreshCw className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => {
                  const v = videoRef.current;
                  if (!v) return;
                  if (v.paused) void v.play();
                  else v.pause();
                }}
                aria-label={playing ? 'Pause' : 'Play'}
                className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
              >
                {playing ? <Pause className="h-4 w-4" /> : <Play className="h-4 w-4" />}
              </button>
            </>
          )}

          {!source.isLive && !source.url.startsWith('blob:') && (
            <button
              type="button"
              onClick={() => {
                if (!source.isEmbed) {
                  const lower = activeUrl.toLowerCase();
                  addDownload({
                    url: activeUrl,
                    title: source.title,
                    posterUrl: source.media?.posterUrl,
                    sourceType: torrentHash
                      ? 'torrent'
                      : activeUrl.includes('/api/bdix/')
                        ? 'bdix'
                        : 'http',
                    format: lower.includes('.m3u8')
                      ? 'm3u8'
                      : lower.includes('.mkv')
                        ? 'mkv'
                        : 'mp4',
                    media: source.media,
                  });
                } else {
                  setShowDownloadModal(true);
                }
              }}
              title="Download in background"
              className="inline-flex h-9 items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547] hover:bg-[#1C2330]"
            >
              <Download className="h-3.5 w-3.5 text-[#FFB547]" />
              <span className="hidden sm:inline">Download</span>
            </button>
          )}

          <a
            href={source.url}
            target="_blank"
            rel="noopener noreferrer"
            title="Open stream URL in new tab"
            className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
          >
            <ExternalLink className="h-4 w-4" />
          </a>
          <button
            type="button"
            onClick={() => setShowInfo(true)}
            title="Player diagnostics"
            className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
          >
            <Info className="h-4 w-4" />
          </button>
        </div>
      </header>

      <div className="relative flex flex-1 items-center justify-center bg-black">
        {source.isEmbed ? (
          <iframe
            key={`${source.url}-${reloadNonce}`}
            src={source.url}
            title={source.title}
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
            className="h-full min-h-[70vh] w-full border-0"
          />
        ) : (
          <>
            <video
              ref={videoRef}
              controls
              playsInline
              crossOrigin="anonymous"
              className="max-h-[calc(100vh-120px)] w-full bg-black"
            />
            {error && (
              <div className="absolute inset-0 flex items-center justify-center bg-black/75 p-6">
                <div className="max-w-md rounded-2xl border border-[#2A3342] bg-[#141821] p-6 text-center">
                  <AlertTriangle className="mx-auto h-9 w-9 text-[#FFB547]" />
                  <h2 className="mt-3 text-base font-bold text-[#F4F5F7]">Stream interrupted</h2>
                  <p className="mt-2 text-xs leading-relaxed text-[#9AA4B2]">{error}</p>
                  <div className="mt-4 flex flex-wrap justify-center gap-2">
                    <button
                      type="button"
                      onClick={() => {
                        setError(null);
                        setReloadNonce((n) => n + 1);
                      }}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-[#E5484D] px-4 py-2 text-xs font-semibold text-white"
                    >
                      <RefreshCw className="h-3.5 w-3.5" />
                      Retry
                    </button>
                    {!isAlreadyProxied && (
                      <button
                        type="button"
                        onClick={() => {
                          setError(null);
                          setUseRelay((v) => !v);
                        }}
                        className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-4 py-2 text-xs font-semibold"
                      >
                        {useRelay ? 'Try direct' : 'Use Relay Proxy'}
                      </button>
                    )}
                    <button
                      type="button"
                      onClick={() => setShowInfo(true)}
                      className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-4 py-2 text-xs font-semibold"
                    >
                      Logs
                    </button>
                  </div>
                </div>
              </div>
            )}
          </>
        )}
      </div>

      {/* Real-time Audio / Subtitle / Quality bar inside the player */}
      {!source.isEmbed &&
        (audioTracks.length > 0 || subtitleTracks.length > 0 || qualityLevels.length > 1) && (
          <div className="flex flex-wrap items-center gap-4 border-t border-[#2A3342]/70 bg-[#090B10] px-4 py-2.5 text-xs">
            {audioTracks.length > 0 && (
              <label className="flex items-center gap-2 text-[#9AA4B2]">
                <Volume2 className="h-4 w-4 text-[#E5484D]" />
                <span className="font-semibold">Audio</span>
                <select
                  value={activeAudio}
                  onChange={(e) => handleAudioChange(Number(e.target.value))}
                  className="rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 py-1 text-xs text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
                >
                  {audioTracks.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.label}
                    </option>
                  ))}
                </select>
              </label>
            )}

            {subtitleTracks.length > 0 && (
              <label className="flex items-center gap-2 text-[#9AA4B2]">
                <Captions className="h-4 w-4 text-[#FFB547]" />
                <span className="font-semibold">Subtitles</span>
                <select
                  value={activeSubtitle}
                  onChange={(e) => handleSubtitleChange(Number(e.target.value))}
                  className="rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 py-1 text-xs text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
                >
                  <option value={-1}>Off</option>
                  {subtitleTracks.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.label}
                    </option>
                  ))}
                </select>
              </label>
            )}

            {qualityLevels.length > 1 && (
              <label className="flex items-center gap-2 text-[#9AA4B2]">
                <SlidersHorizontal className="h-4 w-4" />
                <span className="font-semibold">Quality</span>
                <select
                  value={activeQuality}
                  onChange={(e) => handleQualityChange(Number(e.target.value))}
                  className="rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 py-1 text-xs text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
                >
                  <option value={-1}>Auto</option>
                  {qualityLevels.map((q) => (
                    <option key={q.id} value={q.id}>
                      {q.label}
                    </option>
                  ))}
                </select>
              </label>
            )}
          </div>
        )}

      {showInfo && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4">
          <div className="w-full max-w-lg rounded-2xl border border-[#2A3342] bg-[#141821] p-5">
            <h2 className="text-base font-bold text-[#F4F5F7]">Player diagnostics</h2>
            <div className="mt-3 rounded-xl bg-[#090B10] p-3 font-mono text-[11px] text-[#9AA4B2]">
              <div className="break-all text-[#F4F5F7]">{source.url}</div>
              <div className="mt-1 text-emerald-400">
                Relay proxy: {useRelay ? 'Enabled (Connection: close + auto-retry)' : 'Direct'}
              </div>
              {playerLogs.length > 0 && (
                <div className="mt-3 max-h-56 space-y-1 overflow-y-auto border-t border-[#2A3342] pt-2">
                  {playerLogs.map((l, i) => (
                    <div key={i}>{l}</div>
                  ))}
                </div>
              )}
            </div>
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => void copyInfo()}
                className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3.5 py-2 text-xs font-semibold text-[#F4F5F7]"
              >
                <Copy className="h-3.5 w-3.5" />
                Copy
              </button>
              <button
                type="button"
                onClick={() => setShowInfo(false)}
                className="rounded-lg bg-[#E5484D] px-4 py-2 text-xs font-semibold text-white"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}
      {showDownloadModal && (
        <DownloadOptionsModal
          media={fallbackMedia}
          initialUrl={activeUrl}
          onClose={() => setShowDownloadModal(false)}
        />
      )}
    </div>
  );
}
