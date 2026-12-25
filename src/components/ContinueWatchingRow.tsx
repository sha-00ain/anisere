import React from 'react';
import { Play } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { mediaUid } from '../types/media';
import { getLibraryProgress } from '../types/models';
import { NetworkPoster } from './NetworkPoster';

export function ContinueWatchingRow() {
  const { library, openSourcePlayer } = useApp();
  const items = library.filter((item) => item.status === 'inProgress').slice(0, 12);

  if (items.length === 0) return null;

  return (
    <section className="px-4 py-4 sm:px-6">
      <h2 className="mb-3 text-lg font-bold tracking-tight text-[#F4F5F7]">Continue Watching</h2>
      <div className="no-scrollbar flex gap-3 overflow-x-auto pb-1">
        {items.map((item) => {
          const pct = Math.round(getLibraryProgress(item) * 100);
          return (
            <button
              key={mediaUid(item.media)}
              type="button"
              onClick={() => openSourcePlayer(item.media)}
              className="group flex w-[230px] shrink-0 items-center gap-3 rounded-xl border border-[#2A3342] bg-[#141821] p-2.5 text-left transition-colors hover:border-[#E5484D]/60 hover:bg-[#1C2330]"
            >
              <div className="relative h-16 w-12 shrink-0 overflow-hidden rounded-lg">
                <NetworkPoster url={item.media.posterUrl} alt={item.media.title} />
              </div>
              <div className="min-w-0 flex-1">
                <div className="truncate text-sm font-semibold text-[#F4F5F7]">
                  {item.media.title}
                </div>
                <div className="mt-1.5 h-1 w-full overflow-hidden rounded-full bg-white/10">
                  <div
                    className="h-full rounded-full bg-[#E5484D]"
                    style={{ width: `${Math.max(4, pct)}%` }}
                  />
                </div>
                <div className="mt-1 text-[11px] text-[#9AA4B2] tabular-nums">{pct}% watched</div>
              </div>
              <Play className="h-5 w-5 shrink-0 text-[#E5484D]" />
            </button>
          );
        })}
      </div>
    </section>
  );
}
