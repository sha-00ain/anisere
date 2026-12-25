import React, { useState } from 'react';
import { DownloadCloud, X } from 'lucide-react';
import { useApp } from '../../context/AppContext';
import type { MediaModel } from '../../types/media';

interface AddTorrentModalProps {
  media?: MediaModel;
  onClose: () => void;
}

export function AddTorrentModal({ media, onClose }: AddTorrentModalProps) {
  const { addTorrent } = useApp();
  const [input, setInput] = useState('');
  const [titleHint, setTitleHint] = useState(media?.title ?? '');
  const [error, setError] = useState<string | null>(null);

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = input.trim();
    if (!trimmed) {
      setError('Paste a magnet link or .torrent URL.');
      return;
    }
    const isMagnet = /^magnet:\?/i.test(trimmed);
    const isHttp = /^https?:\/\//i.test(trimmed);
    if (!isMagnet && !isHttp) {
      setError('Enter a magnet:? link or an http(s):// .torrent URL.');
      return;
    }
    setError(null);
    addTorrent(trimmed, titleHint.trim() || undefined);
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
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#E5484D]/15 text-[#E5484D]">
              <DownloadCloud className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">Add torrent</h2>
              <p className="text-xs text-[#9AA4B2]">
                Save a magnet link or .torrent URL to your queue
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

        <form onSubmit={handleSubmit} className="mt-5 space-y-4">
          <div>
            <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
              Magnet link or .torrent URL
            </label>
            <textarea
              rows={3}
              value={input}
              onChange={(e) => {
                setInput(e.target.value);
                if (error) setError(null);
              }}
              placeholder="magnet:?xt=urn:btih:..."
              autoFocus
              className="w-full resize-none rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 font-mono text-xs text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
            />
          </div>

          <div>
            <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
              Title (optional)
            </label>
            <input
              type="text"
              value={titleHint}
              onChange={(e) => setTitleHint(e.target.value)}
              placeholder="Defaults to magnet display name"
              className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
            />
          </div>

          <p className="rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2 text-[11px] leading-relaxed text-[#9AA4B2]">
            Saved magnet links can be streamed directly from the Torrents tab via sequential
            WebTorrent streaming without waiting for a full download.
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
              className="rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              Save torrent
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
