import React, { useState } from 'react';
import { DownloadCloud, Film, Play, Trash2 } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { MEDIA_TYPE_LABEL, mediaUid } from '../types/media';
import { getLibraryProgress } from '../types/models';
import { NetworkPoster } from './NetworkPoster';

type LibraryTab = 'continue' | 'watchlist' | 'favorites' | 'history';

const TABS: Array<{ id: LibraryTab; label: string }> = [
  { id: 'continue', label: 'Continue Watching' },
  { id: 'watchlist', label: 'Watchlist' },
  { id: 'favorites', label: 'Favorites' },
  { id: 'history', label: 'History' },
];

export function LibraryScreen() {
  const { library, openDetails, openSourcePlayer, pushOverlay, removeFromLibrary } = useApp();
  const [tab, setTab] = useState<LibraryTab>('continue');

  const continueItems = library.filter((item) => item.status === 'inProgress');
  const watchlistItems = library.filter((item) => item.status === 'planToWatch');
  const favoriteItems = library.filter((item) => item.isFavorite);
  const historyItems = library.filter(
    (item) => item.status === 'inProgress' || item.status === 'completed'
  );

  const gridItems =
    tab === 'watchlist' ? watchlistItems : tab === 'favorites' ? favoriteItems : historyItems;

  return (
    <div className="min-h-full pb-12">
      <header className="border-b border-[#2A3342]/70 px-4 pt-4 sm:px-6">
        <div className="flex items-center justify-between gap-3">
          <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">My Library</h1>
          <button
            type="button"
            title="Offline Downloads"
            onClick={() => pushOverlay({ type: 'downloads', initialTab: 1 })}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <DownloadCloud className="h-4 w-4" />
            <span className="hidden sm:inline">Downloads</span>
          </button>
        </div>

        <div className="no-scrollbar mt-3 flex gap-6 overflow-x-auto">
          {TABS.map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => setTab(t.id)}
              className={`whitespace-nowrap shrink-0 border-b-2 pb-3 text-sm font-semibold transition-colors ${
                tab === t.id
                  ? 'border-[#E5484D] text-[#F4F5F7]'
                  : 'border-transparent text-[#9AA4B2] hover:text-[#F4F5F7]'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      </header>

      <div className="mx-auto max-w-6xl px-4 py-5 sm:px-6">
        {tab === 'continue' ? (
          continueItems.length === 0 ? (
            <EmptyBox
              title="Nothing in progress"
              message="Content you start watching will appear here so you can pick up where you left off."
            />
          ) : (
            <div className="space-y-3">
              {continueItems.map((item) => {
                const pct = Math.round(getLibraryProgress(item) * 100);
                const uid = mediaUid(item.media);
                return (
                  <div
                    key={uid}
                    className="flex items-center gap-3 rounded-xl border border-[#2A3342] bg-[#141821] p-2.5"
                  >
                    <button
                      type="button"
                      onClick={() => openSourcePlayer(item.media)}
                      className="flex min-w-0 flex-1 items-center gap-3.5 text-left"
                    >
                      <div className="h-24 w-16 shrink-0 overflow-hidden rounded-lg">
                        <NetworkPoster url={item.media.posterUrl} alt={item.media.title} />
                      </div>
                      <div className="min-w-0 flex-1">
                        <div className="truncate text-sm font-bold text-[#F4F5F7]">
                          {item.media.title}
                        </div>
                        <div className="mt-0.5 text-xs text-[#9AA4B2]">
                          {MEDIA_TYPE_LABEL[item.media.type]}
                        </div>
                        <div className="mt-2.5 h-1.5 w-full max-w-sm overflow-hidden rounded-full bg-white/10">
                          <div
                            className="h-full rounded-full bg-[#E5484D]"
                            style={{ width: `${Math.max(4, pct)}%` }}
                          />
                        </div>
                        <div className="mt-1 text-[11px] text-[#9AA4B2] tabular-nums">
                          {pct}% watched
                        </div>
                      </div>
                    </button>
                    <button
                      type="button"
                      aria-label={`Play ${item.media.title}`}
                      onClick={() => openSourcePlayer(item.media)}
                      className="flex h-10 w-10 items-center justify-center rounded-full bg-[#E5484D] text-white hover:bg-[#d63e43]"
                    >
                      <Play className="h-4 w-4 fill-current" />
                    </button>
                    <button
                      type="button"
                      aria-label={`Remove ${item.media.title}`}
                      onClick={() => removeFromLibrary(uid)}
                      className="rounded-lg p-2 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#E5484D]"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                );
              })}
            </div>
          )
        ) : gridItems.length === 0 ? (
          <EmptyBox
            title={
              tab === 'watchlist'
                ? 'Your Watchlist is empty'
                : tab === 'favorites'
                  ? 'No favorites added yet'
                  : 'No watch history yet'
            }
            message="Browse movies, anime, or TV series and add them to your library."
          />
        ) : (
          <div className="grid grid-cols-2 gap-4 sm:grid-cols-4 md:grid-cols-5 lg:grid-cols-6">
            {gridItems.map((item) => (
              <button
                key={mediaUid(item.media)}
                type="button"
                onClick={() => openDetails(item.media)}
                className="group text-left"
              >
                <div className="aspect-[2/3] w-full overflow-hidden rounded-xl border border-[#2A3342]/70 bg-[#141821]">
                  <NetworkPoster url={item.media.posterUrl} alt={item.media.title} />
                </div>
                <div className="mt-1.5 truncate text-xs font-semibold text-[#F4F5F7] group-hover:text-white">
                  {item.media.title}
                </div>
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function EmptyBox({ title, message }: { title: string; message: string }) {
  return (
    <div className="flex flex-col items-center justify-center px-6 py-20 text-center">
      <Film className="h-11 w-11 text-[#9AA4B2]" />
      <h2 className="mt-3 text-base font-bold text-[#F4F5F7]">{title}</h2>
      <p className="mt-1.5 max-w-sm text-sm text-[#9AA4B2]">{message}</p>
    </div>
  );
}
