import React, { useEffect, useRef, useState } from 'react';
import { Delete, Keyboard, Search as SearchIcon, X } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { MediaApi, MissingApiKeyError } from '../services/api';
import type { MediaModel, MediaType } from '../types/media';
import { MediaSection } from './MediaSection';

const SEARCH_TYPES: Array<{ type: MediaType; title: string }> = [
  { type: 'movie', title: 'Movies' },
  { type: 'series', title: 'TV Series' },
  { type: 'anime', title: 'Anime' },
];

const KEY_ROWS = [
  ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
  ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
  ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
  ['Z', 'X', 'C', 'V', 'B', 'N', 'M'],
];

interface SearchBucket {
  items: MediaModel[];
  loading: boolean;
  error: string | null;
}

export function SearchScreen() {
  const { openDetails } = useApp();
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [input, setInput] = useState('');
  const [query, setQuery] = useState('');
  const [showKeyboard, setShowKeyboard] = useState(false);
  const [results, setResults] = useState<Record<MediaType, SearchBucket>>({
    movie: { items: [], loading: false, error: null },
    series: { items: [], loading: false, error: null },
    anime: { items: [], loading: false, error: null },
  });

  useEffect(() => {
    const timer = window.setTimeout(() => {
      setQuery(input.trim());
    }, 450);
    return () => window.clearTimeout(timer);
  }, [input]);

  const runSearch = async (type: MediaType, q: string) => {
    setResults((prev) => ({ ...prev, [type]: { items: [], loading: true, error: null } }));
    try {
      const items = await MediaApi.search(type, q);
      setResults((prev) => ({ ...prev, [type]: { items, loading: false, error: null } }));
    } catch (err) {
      const msg =
        err instanceof MissingApiKeyError
          ? 'TMDB key not included in this build. Rebuild via GitHub Actions with TMDB_API_KEY secret.'
          : err instanceof Error
            ? err.message
            : 'Search failed.';
      setResults((prev) => ({ ...prev, [type]: { items: [], loading: false, error: msg } }));
    }
  };

  useEffect(() => {
    if (query.length < 2) return;
    for (const { type } of SEARCH_TYPES) {
      void runSearch(type, query);
    }
  }, [query]);

  const triggerImmediateSearch = () => {
    const trimmed = input.trim();
    if (trimmed.length >= 2) {
      setQuery(trimmed);
    }
  };

  const pressKey = (ch: string) => {
    setInput((prev) => prev + ch.toLowerCase());
  };

  return (
    <div className="min-h-full pb-12">
      <header className="sticky top-0 z-10 border-b border-[#2A3342]/70 bg-[#090B10]/95 px-4 py-3 backdrop-blur-md sm:px-6">
        <div className="flex max-w-3xl items-center gap-2">
          <div className="flex flex-1 items-center gap-3 rounded-xl border border-[#2A3342] bg-[#141821] px-3.5 py-2.5 focus-within:border-[#E5484D]">
            <SearchIcon className="h-4.5 w-4.5 shrink-0 text-[#9AA4B2]" />
            <input
              ref={inputRef}
              type="search"
              inputMode="search"
              enterKeyHint="search"
              autoComplete="off"
              autoFocus
              value={input}
              onChange={(e) => setInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  triggerImmediateSearch();
                }
              }}
              placeholder="Search movies, series, anime"
              className="w-full bg-transparent text-sm text-[#F4F5F7] placeholder:text-[#9AA4B2] focus:outline-none"
            />
            {input && (
              <button
                type="button"
                onClick={() => {
                  setInput('');
                  setQuery('');
                  inputRef.current?.focus();
                }}
                aria-label="Clear search"
                className="text-[#9AA4B2] hover:text-[#F4F5F7]"
              >
                <X className="h-4 w-4" />
              </button>
            )}
          </div>

          <button
            type="button"
            onClick={() => setShowKeyboard((v) => !v)}
            title="Toggle on-screen TV remote keyboard"
            aria-label="On-screen keyboard"
            className={`inline-flex h-11 shrink-0 items-center gap-1.5 rounded-xl border px-3 text-xs font-semibold transition-colors ${
              showKeyboard
                ? 'border-[#FFB547] bg-[#FFB547]/15 text-[#FFB547]'
                : 'border-[#2A3342] bg-[#141821] text-[#9AA4B2] hover:text-[#F4F5F7]'
            }`}
          >
            <Keyboard className="h-4 w-4" />
            <span className="hidden sm:inline">Keyboard</span>
          </button>
        </div>

        {/* Remote-friendly on-screen keyboard for Android TV */}
        {showKeyboard && (
          <div className="mt-3 max-w-3xl space-y-1.5 rounded-2xl border border-[#2A3342] bg-[#141821] p-3">
            {KEY_ROWS.map((row, ri) => (
              <div key={ri} className="flex flex-wrap justify-center gap-1.5">
                {row.map((ch) => (
                  <button
                    key={ch}
                    type="button"
                    onClick={() => pressKey(ch)}
                    className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342] bg-[#090B10] text-xs font-bold text-[#F4F5F7] hover:border-[#FFB547] hover:bg-[#1C2330]"
                  >
                    {ch}
                  </button>
                ))}
              </div>
            ))}
            <div className="flex flex-wrap justify-center gap-1.5 pt-1">
              <button
                type="button"
                onClick={() => setInput((prev) => prev + ' ')}
                className="h-9 min-w-28 rounded-lg border border-[#2A3342] bg-[#090B10] px-4 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547]"
              >
                Space
              </button>
              <button
                type="button"
                onClick={() => setInput((prev) => prev.slice(0, -1))}
                aria-label="Backspace"
                className="inline-flex h-9 items-center gap-1 rounded-lg border border-[#2A3342] bg-[#090B10] px-3.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547]"
              >
                <Delete className="h-3.5 w-3.5" />
                Delete
              </button>
              <button
                type="button"
                onClick={() => {
                  setInput('');
                  setQuery('');
                }}
                className="h-9 rounded-lg border border-[#2A3342] bg-[#090B10] px-3.5 text-xs font-semibold text-[#9AA4B2] hover:text-[#F4F5F7]"
              >
                Clear
              </button>
              <button
                type="button"
                onClick={() => {
                  triggerImmediateSearch();
                  setShowKeyboard(false);
                }}
                className="h-9 rounded-lg bg-[#E5484D] px-4 text-xs font-bold text-white hover:bg-[#d63e43]"
              >
                Search
              </button>
            </div>
          </div>
        )}
      </header>

      {query.length < 2 ? (
        <div className="flex h-[55vh] flex-col items-center justify-center gap-3 px-6 text-center text-sm text-[#9AA4B2]">
          <p>Type at least 2 characters to search.</p>
          <button
            type="button"
            onClick={() => {
              inputRef.current?.focus();
              setShowKeyboard(true);
            }}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2 text-xs font-semibold text-[#F4F5F7] hover:border-[#FFB547]"
          >
            <Keyboard className="h-4 w-4 text-[#FFB547]" />
            Open remote keyboard
          </button>
        </div>
      ) : (
        <div className="mt-2 space-y-2">
          {SEARCH_TYPES.map(({ type, title }) => {
            const bucket = results[type];
            return (
              <MediaSection
                key={type}
                title={title}
                items={bucket.items}
                loading={bucket.loading}
                error={bucket.error}
                onRetry={() => void runSearch(type, query)}
                onTap={openDetails}
              />
            );
          })}
        </div>
      )}
    </div>
  );
}
