import React, { useState } from 'react';
import { Download, DownloadCloud, Pause, Play, Plus, Trash2 } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { TorrentApi } from '../services/api';
import { isBackendAvailable } from '../services/apiBase';
import { formatBytes, formatSpeed } from '../utils/format';
import { AddTorrentModal } from './modals/AddTorrentModal';

export function TorrentsScreen() {
  const {
    torrents,
    pauseTorrent,
    resumeTorrent,
    removeTorrent,
    pushOverlay,
    openDirectPlayer,
    showToast,
  } = useApp();
  const [showAdd, setShowAdd] = useState(false);

  return (
    <div className="min-h-full pb-12">
      <header className="flex items-center justify-between border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Torrents</h1>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => pushOverlay({ type: 'downloads' })}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <Download className="h-3.5 w-3.5" />
            Downloads
          </button>
          <button
            type="button"
            onClick={() => setShowAdd(true)}
            className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-3.5 py-1.5 text-xs font-bold text-white hover:bg-[#d63e43]"
          >
            <Plus className="h-4 w-4" />
            Add
          </button>
        </div>
      </header>

      <div className="mx-auto max-w-4xl px-4 py-4 sm:px-6">
        <div className="mb-4 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-3 text-xs leading-relaxed text-[#9AA4B2]">
          Magnet links added here can be streamed instantly via the server&apos;s sequential
          WebTorrent engine — click <span className="font-semibold text-sky-300">Stream</span> on
          any magnet to watch without waiting for a full download.
        </div>

        {torrents.length === 0 ? (
          <div className="flex flex-col items-center justify-center py-20 text-center">
            <DownloadCloud className="h-12 w-12 text-[#9AA4B2]" />
            <h2 className="mt-3 text-base font-bold text-[#F4F5F7]">No torrents yet.</h2>
            <p className="mt-1.5 max-w-md text-sm text-[#9AA4B2]">
              Add a magnet link or a .torrent URL for content you have the right to use.
            </p>
          </div>
        ) : (
          <div className="divide-y divide-[#2A3342]/70 overflow-hidden rounded-2xl border border-[#2A3342] bg-[#141821]">
            {torrents.map((t) => (
              <div key={t.id} className="flex flex-wrap items-center justify-between gap-3 p-4">
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-bold text-[#F4F5F7]">{t.name}</div>
                  <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-white/10">
                    <div
                      className="h-full rounded-full bg-[#FFB547]"
                      style={{ width: `${Math.round(t.progress * 100)}%` }}
                    />
                  </div>
                  <div className="mt-1.5 text-xs text-[#9AA4B2] tabular-nums">
                    {t.stateLabel} · {formatBytes(t.totalDone)} / {formatBytes(t.totalWanted)} ·{' '}
                    {formatSpeed(t.downloadRate)} · {t.peers} peers ({t.seeds} seeds)
                  </div>
                  {t.infoHash && (
                    <div className="mt-0.5 truncate font-mono text-[10px] text-[#9AA4B2]/80">
                      Hash: {t.infoHash}
                    </div>
                  )}
                </div>
                <div className="flex shrink-0 items-center gap-1.5">
                  {t.sourceInput.toLowerCase().startsWith('magnet:?') && (
                    <button
                      type="button"
                      onClick={() => {
                        if (!isBackendAvailable()) {
                          const a = document.createElement('a');
                          a.href = t.sourceInput;
                          a.style.display = 'none';
                          document.body.appendChild(a);
                          a.click();
                          document.body.removeChild(a);
                          showToast('Opening magnet link in your torrent/player app...');
                          return;
                        }
                        openDirectPlayer({
                          url: TorrentApi.streamUrl(t.sourceInput),
                          title: t.name,
                          isLive: false,
                          isEmbed: false,
                        });
                        showToast('Connecting to torrent peers...');
                      }}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-sky-500 px-3 py-2 text-xs font-bold text-slate-950 hover:bg-sky-400"
                    >
                      <Play className="h-3.5 w-3.5 fill-current" />
                      Stream
                    </button>
                  )}
                  <button
                    type="button"
                    aria-label={t.isPaused ? 'Resume' : 'Pause'}
                    onClick={() => (t.isPaused ? resumeTorrent(t.id) : pauseTorrent(t.id))}
                    className="rounded-lg border border-[#2A3342] bg-[#1C2330] p-2 text-[#F4F5F7] hover:border-[#9AA4B2]"
                  >
                    {t.isPaused ? <Play className="h-4 w-4" /> : <Pause className="h-4 w-4" />}
                  </button>
                  <button
                    type="button"
                    aria-label="Remove torrent"
                    onClick={() => removeTorrent(t.id)}
                    className="rounded-lg p-2 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#E5484D]"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {showAdd && <AddTorrentModal onClose={() => setShowAdd(false)} />}
    </div>
  );
}
