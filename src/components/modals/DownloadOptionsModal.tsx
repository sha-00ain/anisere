import React, { useState } from 'react';
import { Download, Loader2, Sparkles, X } from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { ExtractorApi } from '../../services/api';
import { baseTitle, type MediaModel } from '../../types/media';
import type { DownloadPriority } from '../../types/models';

interface DownloadOptionsModalProps {
  media: MediaModel;
  initialUrl?: string;
  initialQuality?: string;
  initialFormat?: string;
  onClose: () => void;
}

const QUALITIES = ['Auto', '2160p', '1080p', '720p', '480p'];
const FORMATS = ['mp4', 'mkv', 'm3u8', 'webm'];
const PRIORITIES: Array<{ value: DownloadPriority; label: string }> = [
  { value: 'high', label: 'High' },
  { value: 'normal', label: 'Normal' },
  { value: 'low', label: 'Low' },
];

export function DownloadOptionsModal({
  media,
  initialUrl = '',
  initialQuality = '1080p',
  initialFormat,
  onClose,
}: DownloadOptionsModalProps) {
  const { addDownload, showToast } = useApp();
  const inferredFormat =
    initialFormat ||
    (initialUrl.toLowerCase().includes('.m3u8')
      ? 'm3u8'
      : initialUrl.toLowerCase().includes('.mkv')
        ? 'mkv'
        : initialUrl.toLowerCase().includes('.webm')
          ? 'webm'
          : 'mp4');
  const [url, setUrl] = useState(initialUrl);
  const [quality, setQuality] = useState(initialQuality);
  const [format, setFormat] = useState(inferredFormat);
  const [priority, setPriority] = useState<DownloadPriority>('normal');
  const [error, setError] = useState<string | null>(null);
  const [finding, setFinding] = useState(false);

  const findDirectStream = async () => {
    setFinding(true);
    setError(null);
    try {
      const res = await ExtractorApi.extract({
        title: baseTitle(media.title),
        year: media.year,
        type: media.type,
        tmdbId: media.source === 'tmdb' ? media.sourceId : undefined,
        anilistId: media.source === 'anilist' ? media.sourceId : undefined,
        malId: media.malId,
        season: media.seasonNumber ?? 1,
        episode: media.episodeNumber ?? 1,
        mode: 'bestfreestreaming',
        maxSites: 12,
      });
      const direct = res.streams.find((s) => s.kind !== 'embed');
      if (direct) {
        setUrl(direct.url);
        setFormat(direct.kind === 'hls' ? 'm3u8' : 'mp4');
        if (direct.quality) setQuality(direct.quality);
        showToast(`Found downloadable stream from ${direct.provider}`);
      } else {
        setError('No direct stream found in top BestFreeStreaming mirrors. Paste a direct URL or try BDIX/Torrent.');
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to scan mirrors.');
    } finally {
      setFinding(false);
    }
  };

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = url.trim();
    if (!trimmed) {
      setError('Enter a direct stream URL or tap Find stream below.');
      return;
    }
    const isLocalProxy = trimmed.startsWith('/api/');
    if (!isLocalProxy) {
      try {
        const parsed = new URL(trimmed);
        if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
          setError('Use an http:// or https:// URL.');
          return;
        }
      } catch {
        setError('Enter a valid URL starting with http:// or https://');
        return;
      }
    }
    setError(null);
    addDownload({
      url: trimmed,
      title: media.title,
      posterUrl: media.posterUrl,
      quality,
      format,
      priority,
      sourceType: trimmed.includes('/api/bdix/')
        ? 'bdix'
        : trimmed.includes('/api/torrent/')
          ? 'torrent'
          : 'http',
      media,
    });
    onClose();
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-xs"
      onClick={onClose}
    >
      <div
        className="w-full max-w-lg rounded-2xl border border-[#2A3342] bg-[#141821] p-6 shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#FFB547]/15 text-[#FFB547]">
              <Download className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">Download in app</h2>
              <p className="line-clamp-1 text-xs text-[#9AA4B2]">{media.title}</p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="mt-5 space-y-4">
          <div>
            <div className="mb-1.5 flex items-center justify-between gap-2">
              <label className="text-xs font-semibold text-[#9AA4B2]">
                Direct Stream URL
              </label>
              <button
                type="button"
                disabled={finding}
                onClick={() => void findDirectStream()}
                className="inline-flex items-center gap-1 rounded-lg border border-[#FFB547]/40 bg-[#FFB547]/10 px-2.5 py-1 text-[11px] font-bold text-[#FFB547] hover:bg-[#FFB547]/20 disabled:opacity-60"
              >
                {finding ? (
                  <Loader2 className="h-3 w-3 animate-spin" />
                ) : (
                  <Sparkles className="h-3 w-3" />
                )}
                {finding ? 'Scanning...' : 'Find via BestFreeStreaming'}
              </button>
            </div>
            <input
              type="text"
              value={url}
              onChange={(e) => {
                setUrl(e.target.value);
                if (error) setError(null);
              }}
              placeholder="https://example.com/video.mp4 or .m3u8"
              autoFocus
              className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
            />
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
                Quality
              </label>
              <select
                value={quality}
                onChange={(e) => setQuality(e.target.value)}
                className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2.5 text-sm text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
              >
                {QUALITIES.map((q) => (
                  <option key={q} value={q}>
                    {q}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
                Format
              </label>
              <select
                value={format}
                onChange={(e) => setFormat(e.target.value)}
                className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2.5 text-sm text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
              >
                {FORMATS.map((f) => (
                  <option key={f} value={f}>
                    {f.toUpperCase()}
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div>
            <span className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
              Priority
            </span>
            <div className="grid grid-cols-3 gap-2">
              {PRIORITIES.map((item) => (
                <button
                  key={item.value}
                  type="button"
                  onClick={() => setPriority(item.value)}
                  className={`rounded-xl border px-3 py-2 text-xs font-semibold transition-colors ${
                    priority === item.value
                      ? 'border-[#FFB547] bg-[#FFB547]/15 text-[#FFB547]'
                      : 'border-[#2A3342] bg-[#090B10] text-[#9AA4B2] hover:text-[#F4F5F7]'
                  }`}
                >
                  {item.label}
                </button>
              ))}
            </div>
          </div>

          <p className="rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2 text-[11px] leading-relaxed text-[#9AA4B2]">
            Downloads run automatically in the background right inside AniSere — no browser redirect.
            Watch offline anytime from the Downloads tab.
          </p>

          {error && <p className="text-xs font-medium text-[#E5484D]">{error}</p>}

          <div className="flex flex-wrap items-center justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={onClose}
              className="rounded-xl border border-[#2A3342] px-4 py-2 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
            >
              Cancel
            </button>
            <button
              type="submit"
              className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              <Download className="h-3.5 w-3.5" />
              Download in background
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
