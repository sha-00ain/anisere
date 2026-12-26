import React, { useEffect, useMemo, useState } from 'react';
import { Heart, RefreshCw, Search, Tv, X } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { liveCategoryFor } from '../services/liveTvParser';
import { LIVE_SOURCES, type LiveChannel } from '../types/models';
import { NetworkPoster } from './NetworkPoster';

export function LiveTvScreen() {
  const {
    liveSelectedSource,
    liveCategory,
    setLiveCategory,
    liveStates,
    liveFavorites,
    liveRecents,
    selectLiveSource,
    refreshLiveSource,
    toggleLiveFavorite,
    addLiveRecent,
    openDirectPlayer,
  } = useApp();

  const [query, setQuery] = useState('');

  const currentDef = useMemo(
    () => LIVE_SOURCES.find((s) => s.id === liveSelectedSource) ?? LIVE_SOURCES[0],
    [liveSelectedSource]
  );
  const current = liveStates[liveSelectedSource] ?? {
    channels: [],
    total: 0,
    checked: 0,
    syncing: false,
  };

  useEffect(() => {
    if (!liveStates[liveSelectedSource]) {
      void refreshLiveSource(liveSelectedSource);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [liveSelectedSource]);

  const categories = useMemo(() => {
    const counts = new Map<string, number>();
    for (const ch of current.channels) {
      const cat = liveCategoryFor(currentDef, ch);
      counts.set(cat, (counts.get(cat) ?? 0) + 1);
    }
    const sorted = Array.from(counts.keys())
      .filter((c) => c !== 'Other')
      .sort((a, b) => (counts.get(b) ?? 0) - (counts.get(a) ?? 0));
    return [
      'All',
      ...(liveFavorites.length > 0 ? ['Favorites'] : []),
      ...(liveRecents.length > 0 ? ['Recent'] : []),
      ...sorted,
      ...(counts.has('Other') ? ['Other'] : []),
    ];
  }, [current.channels, currentDef, liveFavorites.length, liveRecents.length]);

  const activeCategory = categories.includes(liveCategory) ? liveCategory : 'All';

  const shown = useMemo(() => {
    const q = query.trim().toLowerCase();
    return current.channels.filter((ch) => {
      if (activeCategory === 'Favorites' && !liveFavorites.includes(ch.id)) return false;
      if (activeCategory === 'Recent' && !liveRecents.includes(ch.id)) return false;
      if (
        activeCategory !== 'All' &&
        activeCategory !== 'Favorites' &&
        activeCategory !== 'Recent' &&
        liveCategoryFor(currentDef, ch) !== activeCategory
      ) {
        return false;
      }
      if (!q) return true;
      return ch.name.toLowerCase().includes(q) || (ch.group ?? '').toLowerCase().includes(q);
    });
  }, [current.channels, activeCategory, currentDef, liveFavorites, liveRecents, query]);

  const playChannel = (ch: LiveChannel) => {
    addLiveRecent(ch.id);
    openDirectPlayer({
      url: ch.url,
      title: ch.name,
      headers: ch.headers,
      isLive: true,
    });
  };

  return (
    <div className="min-h-full pb-12">
      <header className="flex items-center justify-between border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <div className="flex items-center gap-3">
          <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Live TV</h1>
          {current.fromSeed && (
            <span className="text-xs text-[#9AA4B2]">Loaded from bundled seed list</span>
          )}
        </div>
        <button
          type="button"
          onClick={() => void refreshLiveSource(liveSelectedSource)}
          disabled={current.syncing}
          title="Refresh channels"
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342] bg-[#141821] text-[#F4F5F7] hover:bg-[#1C2330] disabled:opacity-50"
        >
          <RefreshCw className={`h-4 w-4 ${current.syncing ? 'animate-spin' : ''}`} />
        </button>
      </header>

      {/* Sources */}
      <div className="no-scrollbar flex items-center gap-2 overflow-x-auto px-4 pt-3 sm:px-6">
        {LIVE_SOURCES.map((src) => {
          const count = liveStates[src.id]?.channels.length ?? 0;
          const active = src.id === liveSelectedSource;
          return (
            <button
              key={src.id}
              type="button"
              onClick={() => {
                setLiveCategory('All');
                selectLiveSource(src.id);
              }}
              className={`inline-flex whitespace-nowrap shrink-0 items-center gap-1.5 rounded-xl border px-3.5 py-1.5 text-xs font-semibold tabular-nums transition-colors ${
                active
                  ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#F4F5F7]'
                  : 'border-[#2A3342] bg-[#1C2330] text-[#9AA4B2] hover:text-[#F4F5F7]'
              }`}
            >
              <Tv className="h-3.5 w-3.5" />
              {count > 0 ? `${src.name} · ${count}` : src.name}
            </button>
          );
        })}
      </div>

      {/* Categories */}
      <div className="no-scrollbar flex items-center gap-2 overflow-x-auto px-4 pt-2.5 sm:px-6">
        {categories.map((cat) => (
          <button
            key={cat}
            type="button"
            onClick={() => setLiveCategory(cat)}
            className={`whitespace-nowrap shrink-0 rounded-xl border px-3 py-1 text-xs font-semibold transition-colors ${
              activeCategory === cat
                ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#F4F5F7]'
                : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2] hover:text-[#F4F5F7]'
            }`}
          >
            {cat}
          </button>
        ))}
      </div>

      {/* Search */}
      <div className="px-4 pt-3 sm:px-6">
        <div className="flex max-w-md items-center gap-2.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-2 focus-within:border-[#E5484D]">
          <Search className="h-4 w-4 shrink-0 text-[#9AA4B2]" />
          <input
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search channels..."
            className="w-full bg-transparent text-sm text-[#F4F5F7] placeholder:text-[#9AA4B2] focus:outline-none"
          />
          {query && (
            <button
              type="button"
              onClick={() => setQuery('')}
              aria-label="Clear search"
              className="text-[#9AA4B2] hover:text-[#F4F5F7]"
            >
              <X className="h-4 w-4" />
            </button>
          )}
        </div>
      </div>

      {current.error && (
        <div className="mx-4 mt-3 text-xs text-[#FFB547] sm:mx-6">
          {current.error} Try another source.
        </div>
      )}

      {current.syncing && current.channels.length === 0 ? (
        <div className="flex flex-col items-center justify-center gap-3 py-20 text-sm text-[#9AA4B2]">
          <div className="h-8 w-8 animate-spin rounded-full border-2 border-[#2A3342] border-t-[#FFB547]" />
          Loading channels...
        </div>
      ) : shown.length === 0 ? (
        <div className="py-20 text-center text-sm text-[#9AA4B2]">
          No channels match this filter. Try another source or search.
        </div>
      ) : (
        <div className="grid grid-cols-2 gap-3 px-4 pt-4 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 xl:grid-cols-6 sm:px-6">
          {shown.map((ch) => {
            const fav = liveFavorites.includes(ch.id);
            return (
              <div
                key={`${ch.id}-${ch.url}`}
                className="group relative flex h-[132px] flex-col rounded-2xl border border-[#2A3342]/70 bg-[#141821] p-2.5 transition-colors hover:border-[#E5484D]/60 hover:bg-[#1C2330]"
              >
                <div className="flex items-center justify-between">
                  <span className="inline-flex items-center gap-1.5 text-[10px] font-bold tracking-wide text-[#F4F5F7]">
                    <span className="h-1.5 w-1.5 rounded-full bg-emerald-400" />
                    LIVE
                  </span>
                  <button
                    type="button"
                    aria-label={fav ? 'Remove favorite' : 'Add favorite'}
                    onClick={(e) => {
                      e.stopPropagation();
                      toggleLiveFavorite(ch.id);
                    }}
                    className="p-0.5 text-[#9AA4B2] hover:text-[#E5484D]"
                  >
                    <Heart className={`h-4 w-4 ${fav ? 'fill-[#E5484D] text-[#E5484D]' : ''}`} />
                  </button>
                </div>
                <button
                  type="button"
                  onClick={() => playChannel(ch)}
                  className="flex flex-1 flex-col items-center justify-between pt-1"
                >
                  <div className="flex h-14 w-full items-center justify-center px-2">
                    <NetworkPoster url={ch.logo} alt={ch.name} fit="contain" />
                  </div>
                  <div className="w-full truncate text-center text-xs font-bold text-[#F4F5F7]">
                    {ch.name}
                  </div>
                </button>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
