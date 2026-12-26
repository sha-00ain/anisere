import React, { useEffect, useMemo, useRef, useState } from 'react';
import { ArrowUpRight, Film, Loader2, Search, Star, Tv, X } from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { MediaApi, MissingApiKeyError } from '../../services/api';
import { MEDIA_TYPE_LABEL, type MediaModel, type MediaType } from '../../types/media';
import { NetworkPoster } from '../NetworkPoster';

interface QuickSearchModalProps {
  onClose: () => void;
}

const FILTER_TABS: Array<{ id: 'all' | MediaType; label: string }> = [
  { id: 'all', label: 'All' },
  { id: 'anime', label: 'Anime' },
  { id: 'series', label: 'Series' },
  { id: 'movie', label: 'Movies' },
];

export function QuickSearchModal({ onClose }: QuickSearchModalProps) {
  const { openDetails, setActiveTab, tmdbConfigured } = useApp();
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState<'all' | MediaType>('all');
  const [results, setResults] = useState<MediaModel[]>([]);
  const [loading, setLoading] = useState(false);
  const [selectedIdx, setSelectedIdx] = useState(0);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);

  const inputRef = useRef<HTMLInputElement>(null);
  const reqIdRef = useRef(0);

  // Immediately focus input so Android / Android TV soft keyboard opens right away
  useEffect(() => {
    const id = window.setTimeout(() => {
      inputRef.current?.focus();
    }, 40);
    return () => window.clearTimeout(id);
  }, []);

  // Fast live search while typing (180ms debounce + stale-request cancellation)
  useEffect(() => {
    const trimmed = query.trim();
    if (trimmed.length < 2) {
      setResults([]);
      setLoading(false);
      setErrorMsg(null);
      setSelectedIdx(0);
      return;
    }

    const myReqId = ++reqIdRef.current;
    setLoading(true);
    setErrorMsg(null);

    const timer = window.setTimeout(async () => {
      const types: MediaType[] = tmdbConfigured
        ? ['anime', 'series', 'movie']
        : ['anime', 'series'];

      try {
        const batches = await Promise.allSettled(types.map((t) => MediaApi.search(t, trimmed)));
        if (reqIdRef.current !== myReqId) return;

        const merged: MediaModel[] = [];
        const seen = new Set<string>();
        let anyError = false;

        for (const res of batches) {
          if (res.status === 'fulfilled') {
            for (const item of res.value.slice(0, 10)) {
              const key = `${item.type}:${item.sourceId}`;
              if (!seen.has(key)) {
                seen.add(key);
                merged.push(item);
              }
            }
          } else if (!(res.reason instanceof MissingApiKeyError)) {
            anyError = true;
          }
        }

        // Rank exact / prefix title matches first for snappy live feel
        const q = trimmed.toLowerCase();
        merged.sort((a, b) => {
          const at = a.title.toLowerCase();
          const bt = b.title.toLowerCase();
          const aScore = at === q ? 3 : at.startsWith(q) ? 2 : at.includes(q) ? 1 : 0;
          const bScore = bt === q ? 3 : bt.startsWith(q) ? 2 : bt.includes(q) ? 1 : 0;
          if (bScore !== aScore) return bScore - aScore;
          return (b.rating || 0) - (a.rating || 0);
        });

        setResults(merged);
        setSelectedIdx(0);
        if (merged.length === 0 && anyError) {
          setErrorMsg('Search encountered a network error. Try again.');
        }
      } finally {
        if (reqIdRef.current === myReqId) {
          setLoading(false);
        }
      }
    }, 180);

    return () => window.clearTimeout(timer);
  }, [query, tmdbConfigured]);

  const filtered = useMemo(() => {
    if (filter === 'all') return results;
    return results.filter((r) => r.type === filter);
  }, [results, filter]);

  const counts = useMemo(() => {
    const map: Record<string, number> = { all: results.length };
    for (const r of results) {
      map[r.type] = (map[r.type] ?? 0) + 1;
    }
    return map;
  }, [results]);

  const pickItem = (media: MediaModel) => {
    onClose();
    openDetails(media);
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      onClose();
    } else if (e.key === 'ArrowDown' && filtered.length > 0) {
      e.preventDefault();
      setSelectedIdx((prev) => (prev + 1) % filtered.length);
    } else if (e.key === 'ArrowUp' && filtered.length > 0) {
      e.preventDefault();
      setSelectedIdx((prev) => (prev - 1 + filtered.length) % filtered.length);
    } else if (e.key === 'Enter' && filtered[selectedIdx]) {
      e.preventDefault();
      pickItem(filtered[selectedIdx]);
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-start justify-center bg-black/70 px-3 pt-[calc(2.5rem+env(safe-area-inset-top))] backdrop-blur-md sm:px-6 sm:pt-16"
      onClick={onClose}
      role="dialog"
      aria-modal="true"
      aria-label="Live search"
    >
      <div
        data-no-tab-swipe="true"
        onClick={(e) => e.stopPropagation()}
        onKeyDown={handleKeyDown}
        className="flex max-h-[82vh] w-full max-w-2xl flex-col overflow-hidden rounded-2xl border border-white/15 bg-[#0D111A]/95 shadow-[0_24px_80px_rgba(0,0,0,0.75)] backdrop-blur-xl"
      >
        {/* Glassy Search Input Row */}
        <div className="flex items-center gap-3 border-b border-white/10 px-4 py-3.5 sm:px-5">
          {loading ? (
            <Loader2 className="h-5 w-5 shrink-0 animate-spin text-[#FFB547]" />
          ) : (
            <Search className="h-5 w-5 shrink-0 text-[#FFB547]" />
          )}
          <input
            ref={inputRef}
            type="search"
            enterKeyHint="search"
            autoComplete="off"
            autoFocus
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search anime, movies, series, drama..."
            className="w-full bg-transparent text-base font-medium text-[#F4F5F7] placeholder-[#9AA4B2]/75 focus:outline-none sm:text-[17px]"
          />
          {query && (
            <button
              type="button"
              onClick={() => {
                setQuery('');
                inputRef.current?.focus();
              }}
              aria-label="Clear search"
              className="rounded-lg p-1.5 text-[#9AA4B2] transition-colors hover:bg-white/10 hover:text-white"
            >
              <X className="h-4 w-4" />
            </button>
          )}
          <button
            type="button"
            onClick={onClose}
            className="shrink-0 rounded-lg border border-white/15 bg-white/5 px-2.5 py-1 text-[11px] font-semibold text-[#9AA4B2] transition-colors hover:bg-white/10 hover:text-white"
          >
            Esc
          </button>
        </div>

        {/* Category Filter Tabs */}
        {results.length > 0 && (
          <div className="no-scrollbar flex items-center gap-1.5 overflow-x-auto border-b border-white/10 px-4 py-2.5 sm:px-5">
            {FILTER_TABS.filter((t) => t.id === 'all' || (counts[t.id] ?? 0) > 0).map((tab) => {
              const active = filter === tab.id;
              return (
                <button
                  key={tab.id}
                  type="button"
                  onClick={() => {
                    setFilter(tab.id);
                    setSelectedIdx(0);
                  }}
                  className={`whitespace-nowrap shrink-0 rounded-lg px-3 py-1 text-xs font-semibold transition-colors ${
                    active
                      ? 'bg-[#E5484D] text-white'
                      : 'bg-white/5 text-[#9AA4B2] hover:bg-white/10 hover:text-white'
                  }`}
                >
                  {tab.label}
                  <span className="ml-1.5 text-[10px] opacity-80 tabular-nums">
                    {counts[tab.id] ?? 0}
                  </span>
                </button>
              );
            })}
          </div>
        )}

        {/* Live Results List */}
        <div className="flex-1 overflow-y-auto px-3 py-2.5 sm:px-4">
          {query.trim().length < 2 ? (
            <div className="flex flex-col items-center justify-center gap-2 py-12 text-center">
              <Search className="h-8 w-8 text-[#9AA4B2]/40" />
              <p className="text-sm font-medium text-[#D0D5DD]">
                Start typing for instant live results
              </p>
              <p className="text-xs text-[#9AA4B2]">
                {tmdbConfigured
                  ? 'Searches Anime, Series, Movies, and Asian Drama simultaneously'
                  : 'Searches Anime and Series instantly'}
              </p>
            </div>
          ) : errorMsg ? (
            <p className="py-10 text-center text-xs text-[#FFB547]">{errorMsg}</p>
          ) : !loading && filtered.length === 0 ? (
            <div className="py-12 text-center">
              <p className="text-sm font-semibold text-[#F4F5F7]">
                No matches for &ldquo;{query.trim()}&rdquo;
              </p>
              <p className="mt-1 text-xs text-[#9AA4B2]">
                Try a shorter title or alternate spelling.
              </p>
            </div>
          ) : (
            <div className="space-y-1">
              {filtered.map((item, idx) => {
                const isSelected = idx === selectedIdx;
                return (
                  <button
                    key={`${item.type}-${item.sourceId}`}
                    type="button"
                    onMouseEnter={() => setSelectedIdx(idx)}
                    onClick={() => pickItem(item)}
                    className={`flex w-full items-center gap-3 rounded-xl px-2.5 py-2 text-left transition-colors ${
                      isSelected ? 'bg-white/10 ring-1 ring-[#FFB547]/50' : 'hover:bg-white/5'
                    }`}
                  >
                    <div className="h-14 w-10 shrink-0 overflow-hidden rounded-lg bg-[#141821]">
                      <NetworkPoster url={item.posterUrl} alt={item.title} />
                    </div>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-sm font-bold text-[#F4F5F7]">{item.title}</p>
                      <div className="mt-0.5 flex flex-wrap items-center gap-2 text-[11px] text-[#9AA4B2]">
                        <span className="inline-flex items-center gap-1 font-semibold text-[#FFB547]">
                          {item.type === 'movie' ? (
                            <Film className="h-3 w-3" />
                          ) : (
                            <Tv className="h-3 w-3" />
                          )}
                          {MEDIA_TYPE_LABEL[item.type]}
                        </span>
                        {item.year && <span className="tabular-nums">{item.year}</span>}
                        {item.rating > 0 && (
                          <span className="inline-flex items-center gap-0.5 tabular-nums text-[#F4F5F7]/85">
                            <Star className="h-3 w-3 fill-[#FFB547] text-[#FFB547]" />
                            {item.rating.toFixed(1)}
                          </span>
                        )}
                      </div>
                      {item.overview && (
                        <p className="mt-0.5 line-clamp-1 text-[11px] text-[#9AA4B2]/80">
                          {item.overview}
                        </p>
                      )}
                    </div>
                    <ArrowUpRight className="h-4 w-4 shrink-0 text-[#9AA4B2]" />
                  </button>
                );
              })}
            </div>
          )}
        </div>

        {/* Footer quick link */}
        <div className="flex items-center justify-between border-t border-white/10 px-4 py-2.5 text-[11px] text-[#9AA4B2] sm:px-5">
          <span className="truncate">
            {filtered.length > 0
              ? `${filtered.length} live result${filtered.length === 1 ? '' : 's'}`
              : 'Instant Live Search'}
          </span>
          <button
            type="button"
            onClick={() => {
              onClose();
              setActiveTab('search');
            }}
            className="whitespace-nowrap font-semibold text-[#FFB547] hover:underline"
          >
            Open full Search tab
          </button>
        </div>
      </div>
    </div>
  );
}
