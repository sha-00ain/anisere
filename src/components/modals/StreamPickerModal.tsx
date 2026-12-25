import React, { useMemo, useState } from 'react';
import { Link2, Play, X } from 'lucide-react';
import { useApp } from '../../context/AppContext';
import {
  apiUrl,
  isBackendAvailable,
  parseJsonSafely,
  resolveProxyUrl,
} from '../../services/apiBase';
import type { MediaModel } from '../../types/media';

interface StreamPickerModalProps {
  media: MediaModel;
  onClose: () => void;
}

const VIDEO_EXT_RE = /\.(m3u8|mp4|mkv|webm|mov|m4v)(\?|#|$)/i;

export function StreamPickerModal({ media, onClose }: StreamPickerModalProps) {
  const { openDirectPlayer, showToast } = useApp();
  const [url, setUrl] = useState('');
  const [title, setTitle] = useState(media.title);
  const [embedMode, setEmbedMode] = useState<'auto' | 'embed' | 'direct'>('auto');
  const [error, setError] = useState<string | null>(null);

  const detectedEmbed = useMemo(() => {
    const trimmed = url.trim();
    if (!trimmed) return false;
    if (embedMode === 'embed') return true;
    if (embedMode === 'direct') return false;
    return !VIDEO_EXT_RE.test(trimmed);
  }, [url, embedMode]);

  const handlePlay = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = url.trim();
    if (!trimmed) {
      setError('Paste a stream or embed link.');
      return;
    }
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
    setError(null);
    onClose();
    openDirectPlayer({
      url: trimmed,
      title: title.trim() || media.title,
      isEmbed: detectedEmbed,
      media,
    });
    showToast(`Opening ${title.trim() || media.title}`);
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
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#E5484D]/15 text-[#E5484D]">
              <Link2 className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">Play custom link</h2>
              <p className="text-xs text-[#9AA4B2]">Direct .m3u8/.mp4 streams or web embed pages</p>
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

        <form onSubmit={handlePlay} className="mt-5 space-y-4">
          <div>
            <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
              Stream or embed URL
            </label>
            <input
              type="url"
              value={url}
              onChange={(e) => {
                setUrl(e.target.value);
                if (error) setError(null);
              }}
              placeholder="https://example.com/video.m3u8"
              autoFocus
              className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
            />
          </div>

          <div>
            <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
              Display title
            </label>
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder={media.title}
              className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
            />
          </div>

          <div>
            <span className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">Playback mode</span>
            <div className="grid grid-cols-3 gap-2">
              {(
                [
                  ['auto', 'Auto-detect'],
                  ['direct', 'Direct video'],
                  ['embed', 'Web embed'],
                ] as const
              ).map(([value, label]) => (
                <button
                  key={value}
                  type="button"
                  onClick={() => setEmbedMode(value)}
                  className={`rounded-xl border px-3 py-2 text-xs font-semibold transition-colors ${
                    embedMode === value
                      ? 'border-[#E5484D] bg-[#E5484D]/15 text-[#F4F5F7]'
                      : 'border-[#2A3342] bg-[#090B10] text-[#9AA4B2] hover:text-[#F4F5F7]'
                  }`}
                >
                  {label}
                </button>
              ))}
            </div>
            {url.trim() && embedMode === 'auto' && (
              <p className="mt-1.5 text-[11px] text-[#9AA4B2]">
                Will open as {detectedEmbed ? 'an embedded web player' : 'a direct video stream'}.
              </p>
            )}
          </div>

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
              type="button"
              onClick={async () => {
                const trimmed = url.trim();
                if (!trimmed) {
                  setError('Paste a MovieBox or video webpage link first.');
                  return;
                }
                try {
                  setError(null);
                  if (!isBackendAvailable()) {
                    setError('Link extraction needs an AniSere server URL configured in Settings.');
                    return;
                  }
                  const res = await fetch(apiUrl('/api/sources/unwrap'), {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ url: trimmed }),
                  });
                  const parsed = await parseJsonSafely<{
                    streams?: Array<{
                      url: string;
                      label: string;
                      kind: 'hls' | 'mp4' | 'embed';
                      referer?: string;
                    }>;
                    error?: string;
                  }>(res);
                  if (
                    !res.ok ||
                    !parsed.ok ||
                    !parsed.data.streams ||
                    parsed.data.streams.length === 0
                  ) {
                    setError(
                      (parsed.ok ? parsed.data.error : undefined) ||
                        'No playable video found inside that page.'
                    );
                    return;
                  }
                  const best = parsed.data.streams[0];
                  onClose();
                  openDirectPlayer({
                    url:
                      best.kind === 'hls'
                        ? resolveProxyUrl(
                            `/api/live/proxy?${new URLSearchParams({ url: best.url, ...(best.referer ? { referer: best.referer } : {}) }).toString()}`,
                            best.url
                          )
                        : best.kind === 'mp4'
                          ? resolveProxyUrl(
                              `/api/bdix/stream?${new URLSearchParams({ url: best.url, ...(best.referer ? { referer: best.referer } : {}) }).toString()}`,
                              best.url
                            )
                          : best.url,
                    title: best.label || title.trim() || media.title,
                    isEmbed: best.kind === 'embed',
                    media,
                  });
                  showToast(`Extracted ${best.kind.toUpperCase()} stream!`);
                } catch {
                  setError('Could not scrape media from that link.');
                }
              }}
              className="inline-flex items-center gap-1.5 rounded-xl border border-[#FFB547]/50 bg-[#FFB547]/15 px-3.5 py-2 text-xs font-bold text-[#FFB547] hover:bg-[#FFB547]/25"
            >
              Extract video
            </button>
            <button
              type="submit"
              className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              <Play className="h-3.5 w-3.5 fill-current" />
              Play now
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
