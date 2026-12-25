import React, { useEffect, useState } from 'react';
import {
  ArrowLeft,
  ExternalLink,
  Film,
  Folder,
  Loader2,
  Play,
  X,
} from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { BdixApi } from '../../services/api';
import type { BdixDirEntry, BdixServer } from '../../types/models';

interface BdixBrowserModalProps {
  server: BdixServer;
  onClose: () => void;
}

export function BdixBrowserModal({ server, onClose }: BdixBrowserModalProps) {
  const { openDirectPlayer, showToast } = useApp();
  const [history, setHistory] = useState<string[]>([server.baseUrl]);
  const [entries, setEntries] = useState<BdixDirEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const currentUrl = history[history.length - 1];

  useEffect(() => {
    let active = true;
    setLoading(true);
    setError(null);
    BdixApi.browse(currentUrl)
      .then((res) => {
        if (active) setEntries(res.entries);
      })
      .catch((err) => {
        if (active) {
          setError(err instanceof Error ? err.message : 'Could not open folder.');
          setEntries([]);
        }
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [currentUrl]);

  const goBack = () => {
    if (history.length > 1) {
      setHistory((prev) => prev.slice(0, -1));
    }
  };

  const playVideo = (entry: BdixDirEntry) => {
    onClose();
    openDirectPlayer({
      url: BdixApi.streamProxyUrl(entry.url),
      title: entry.name,
      isLive: false,
      isEmbed: false,
    });
    showToast(`Playing ${entry.name}`);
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
          <div className="min-w-0 flex-1">
            <h2 className="truncate text-base font-bold text-[#F4F5F7]">{server.name}</h2>
            <p className="truncate font-mono text-[11px] text-[#9AA4B2]">{currentUrl}</p>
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

        <div className="flex items-center justify-between border-b border-[#2A3342]/50 bg-[#090B10] px-6 py-2.5">
          <button
            type="button"
            onClick={goBack}
            disabled={history.length <= 1}
            className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1 text-xs font-semibold text-[#F4F5F7] disabled:opacity-40"
          >
            <ArrowLeft className="h-3.5 w-3.5" />
            Up folder
          </button>
          <a
            href={currentUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1 text-xs font-semibold text-[#9AA4B2] hover:text-[#F4F5F7]"
          >
            Open in browser
            <ExternalLink className="h-3.5 w-3.5" />
          </a>
        </div>

        <div className="flex-1 overflow-y-auto px-4 py-3">
          {loading ? (
            <div className="flex items-center justify-center gap-2 py-12 text-xs text-[#9AA4B2]">
              <Loader2 className="h-4 w-4 animate-spin text-[#E5484D]" />
              Loading folder contents...
            </div>
          ) : error ? (
            <p className="py-10 text-center text-xs text-[#9AA4B2]">{error}</p>
          ) : entries.length === 0 ? (
            <p className="py-10 text-center text-xs text-[#9AA4B2]">
              No folders or playable videos found at this level.
            </p>
          ) : (
            <div className="divide-y divide-[#2A3342]/50">
              {entries.map((entry) => (
                <div
                  key={entry.url}
                  className="flex items-center justify-between gap-3 rounded-xl px-3 py-2.5 hover:bg-[#1C2330]/70"
                >
                  {entry.isDir ? (
                    <button
                      type="button"
                      onClick={() => setHistory((prev) => [...prev, entry.url])}
                      className="flex min-w-0 flex-1 items-center gap-3 text-left"
                    >
                      <Folder className="h-4 w-4 shrink-0 text-[#FFB547]" />
                      <span className="truncate text-sm font-medium text-[#F4F5F7]">
                        {entry.name}
                      </span>
                    </button>
                  ) : (
                    <>
                      <button
                        type="button"
                        onClick={() => playVideo(entry)}
                        className="flex min-w-0 flex-1 items-center gap-3 text-left"
                      >
                        <Film className="h-4 w-4 shrink-0 text-[#E5484D]" />
                        <span className="truncate text-sm font-medium text-[#F4F5F7]">
                          {entry.name}
                        </span>
                      </button>
                      <button
                        type="button"
                        onClick={() => playVideo(entry)}
                        className="inline-flex shrink-0 items-center gap-1 rounded-lg bg-[#E5484D] px-2.5 py-1 text-[11px] font-bold text-white hover:bg-[#d63e43]"
                      >
                        <Play className="h-3 w-3 fill-current" />
                        Play
                      </button>
                    </>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
