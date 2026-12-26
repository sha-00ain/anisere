import React, { useEffect, useState } from 'react';
import {
  BookmarkPlus,
  DownloadCloud,
  Loader2,
  Play,
  RefreshCw,
  Search,
  Sparkles,
  X,
} from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { TorrentApi } from '../../services/api';
import { isBackendAvailable } from '../../services/apiBase';
import { baseTitle, type MediaModel } from '../../types/media';
import type { TorrentSearchResult } from '../../types/models';
import { AddTorrentModal } from './AddTorrentModal';

interface TorrentSearchModalProps {
  media: MediaModel;
  onClose: () => void;
}

export function TorrentSearchModal({ media, onClose }: TorrentSearchModalProps) {
  const { openDirectPlayer, addTorrent, showToast } = useApp();
  const [searching, setSearching] = useState(false);
  const [results, setResults] = useState<TorrentSearchResult[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [showManual, setShowManual] = useState(false);

  const runSearch = async () => {
    setSearching(true);
    setError(null);
    setResults([]);
    try {
      const list = await TorrentApi.search({
        title: baseTitle(media.title),
        altTitles: media.altTitles,
        year: media.year,
        type: media.type,
        season: media.seasonNumber,
        episode: media.episodeNumber,
      });
      setResults(list);
      if (list.length === 0) {
        setError('No seeded torrents found for this title. Try pasting a magnet link manually.');
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Torrent search failed.');
    } finally {
      setSearching(false);
    }
  };

  useEffect(() => {
    void runSearch();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  if (showManual) {
    return <AddTorrentModal media={media} onClose={onClose} />;
  }

  const streamResult = (r: TorrentSearchResult) => {
    if (!isBackendAvailable()) {
      const a = document.createElement('a');
      a.href = r.magnet;
      a.style.display = 'none';
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      showToast('Opening magnet link in your torrent/player app (VLC/TorrServe/Flud)...');
      onClose();
      return;
    }
    onClose();
    openDirectPlayer({
      url: TorrentApi.streamUrl(r.magnet, {
        season: media.seasonNumber,
        episode: media.episodeNumber,
      }),
      title: r.title,
      isLive: false,
      isEmbed: false,
      media,
    });
    showToast(`Connecting to peers (${r.source})...`);
  };

  const saveResult = (r: TorrentSearchResult) => {
    addTorrent(r.magnet, r.title);
    showToast('Saved to Torrents queue.');
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-xs"
      onClick={onClose}
    >
      <div
        className="flex max-h-[86vh] w-full max-w-2xl flex-col rounded-2xl border border-[#2A3342] bg-[#141821] shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-[#2A3342]/70 px-6 py-4">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-sky-500/15 text-sky-400">
              <DownloadCloud className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">Torrent instant stream</h2>
              <p className="line-clamp-1 text-xs text-[#9AA4B2]">
                Searching YTS, APIBay & Nyaa for “{baseTitle(media.title)}”
              </p>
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

        <div className="flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-xs text-[#9AA4B2] tabular-nums">
              {searching
                ? 'Searching active seeded torrents...'
                : `Found ${results.length} torrent${results.length === 1 ? '' : 's'} ready to stream`}
            </span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => void runSearch()}
                disabled={searching}
                className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#9AA4B2] disabled:opacity-50"
              >
                <RefreshCw className={`h-3.5 w-3.5 ${searching ? 'animate-spin' : ''}`} />
                Rescan
              </button>
              <button
                type="button"
                onClick={() => setShowManual(true)}
                className="rounded-lg border border-[#2A3342] px-3 py-1.5 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
              >
                Paste magnet
              </button>
            </div>
          </div>

          <div className="flex items-center gap-2 rounded-xl border border-sky-500/25 bg-sky-500/10 px-3.5 py-2.5 text-[11px] leading-relaxed text-sky-200/90">
            <Sparkles className="h-4 w-4 shrink-0 text-sky-400" />
            Streams sequentially right from peers without waiting for a full download. Higher seeds
            start faster and buffer less.
          </div>

          {searching && (
            <div className="flex flex-col items-center justify-center gap-2 py-12 text-[#9AA4B2]">
              <Loader2 className="h-7 w-7 animate-spin text-sky-400" />
              <p className="text-xs">Scanning torrent indexes and ranking by seeds & quality...</p>
            </div>
          )}

          {!searching && error && (
            <div className="rounded-xl border border-[#2A3342] bg-[#090B10] p-6 text-center">
              <Search className="mx-auto h-7 w-7 text-[#9AA4B2]" />
              <p className="mt-2 text-xs leading-relaxed text-[#9AA4B2]">{error}</p>
              <button
                type="button"
                onClick={() => setShowManual(true)}
                className="mt-3 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3.5 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:border-sky-400"
              >
                Paste magnet link
              </button>
            </div>
          )}

          {!searching && results.length > 0 && (
            <div className="space-y-2.5">
              {results.map((r) => (
                <div
                  key={r.id}
                  className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-[#2A3342] bg-[#090B10] p-3.5"
                >
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-sm font-bold text-[#F4F5F7]">{r.title}</div>
                    <div className="mt-1 flex flex-wrap items-center gap-2 text-[11px] text-[#9AA4B2] tabular-nums">
                      <span className="rounded bg-sky-500/15 px-1.5 py-0.5 font-semibold text-sky-300">
                        {r.source}
                      </span>
                      {r.quality && (
                        <span className="rounded bg-[#1C2330] px-1.5 py-0.5 font-semibold text-[#F4F5F7]">
                          {r.quality}
                        </span>
                      )}
                      <span>{r.sizeLabel}</span>
                      <span className="text-emerald-400">{r.seeds} seeds</span>
                      <span>{r.peers} peers</span>
                    </div>
                  </div>
                  <div className="flex shrink-0 items-center gap-2">
                    <button
                      type="button"
                      onClick={() => saveResult(r)}
                      title="Save to Torrents queue"
                      className="rounded-lg border border-[#2A3342] bg-[#141821] p-2 text-[#9AA4B2] hover:text-[#F4F5F7]"
                    >
                      <BookmarkPlus className="h-3.5 w-3.5" />
                    </button>
                    <button
                      type="button"
                      onClick={() => streamResult(r)}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-sky-500 px-3.5 py-2 text-xs font-bold text-slate-950 hover:bg-sky-400"
                    >
                      <Play className="h-3.5 w-3.5 fill-current" />
                      Stream
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
