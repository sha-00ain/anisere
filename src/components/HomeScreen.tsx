import React, { useCallback, useEffect, useState } from 'react';
import { Download, HardDrive, Search, Settings, DownloadCloud } from 'lucide-react';
import anisereIcon from '../assets/anisere-icon.png';
import { useApp } from '../context/AppContext';
import { MediaApi, MissingApiKeyError } from '../services/api';
import type { MediaModel } from '../types/media';
import { ContinueWatchingRow } from './ContinueWatchingRow';
import { HeroCarousel } from './HeroCarousel';
import { MediaSection } from './MediaSection';
import { TmdbNotice } from './TmdbNotice';

interface RowDef {
  id: string;
  title: string;
  tmdbOnly?: boolean;
  load: () => Promise<MediaModel[]>;
}

const HOME_ROWS: RowDef[] = [
  { id: 'trending_anime', title: 'Trending Anime', load: MediaApi.trendingAnime },
  {
    id: 'trending_movies',
    title: 'Trending Movies',
    tmdbOnly: true,
    load: MediaApi.trendingMovies,
  },
  { id: 'popular_series', title: 'Popular Series', load: MediaApi.popularSeries },
  { id: 'popular_anime', title: 'Popular Anime', load: MediaApi.popularAnime },
  { id: 'seasonal_anime', title: 'Airing This Season', load: MediaApi.seasonalAnime },
  { id: 'k_drama', title: 'K-Drama', tmdbOnly: true, load: () => MediaApi.discoverDrama('KR') },
  { id: 'popular_movies', title: 'Popular Movies', tmdbOnly: true, load: MediaApi.popularMovies },
  { id: 'c_drama', title: 'C-Drama', tmdbOnly: true, load: () => MediaApi.discoverDrama('CN') },
  { id: 'top_series', title: 'Top Rated Series', tmdbOnly: true, load: MediaApi.topRatedSeries },
  { id: 'j_drama', title: 'J-Drama', tmdbOnly: true, load: () => MediaApi.discoverDrama('JP') },
  { id: 'top_movies', title: 'Top Rated Movies', tmdbOnly: true, load: MediaApi.topRatedMovies },
  { id: 'th_drama', title: 'Thai Drama', tmdbOnly: true, load: () => MediaApi.discoverDrama('TH') },
  {
    id: 'tr_drama',
    title: 'Turkish Drama',
    tmdbOnly: true,
    load: () => MediaApi.discoverDrama('TR'),
  },
  {
    id: 'pk_drama',
    title: 'Pakistani Drama',
    tmdbOnly: true,
    load: () => MediaApi.discoverDrama('PK'),
  },
  { id: 'upcoming_anime', title: 'Upcoming Anime', load: MediaApi.upcomingAnime },
];

interface RowState {
  items: MediaModel[];
  loading: boolean;
  error: string | null;
}

export function HomeScreen() {
  const { tmdbConfigured, openDetails, setActiveTab, pushOverlay, setQuickSearchOpen, addLog } =
    useApp();
  const [rows, setRows] = useState<Record<string, RowState>>({});

  const loadRow = useCallback(
    async (row: RowDef) => {
      setRows((prev) => ({
        ...prev,
        [row.id]: { items: prev[row.id]?.items ?? [], loading: true, error: null },
      }));
      try {
        const items = await row.load();
        setRows((prev) => ({
          ...prev,
          [row.id]: { items, loading: false, error: null },
        }));
      } catch (err) {
        const msg =
          err instanceof MissingApiKeyError
            ? 'TMDB key missing in this build.'
            : err instanceof Error
              ? err.message
              : 'Failed to load.';
        if (!(err instanceof MissingApiKeyError)) {
          addLog(`Home (${row.title}): ${msg}`);
        }
        setRows((prev) => ({
          ...prev,
          [row.id]: { items: [], loading: false, error: msg },
        }));
      }
    },
    [addLog]
  );

  useEffect(() => {
    const visible = HOME_ROWS.filter((r) => !r.tmdbOnly || tmdbConfigured);
    // Load top rows immediately so home populates fast without hammering APIs
    visible.forEach((row) => {
      void loadRow(row);
    });
  }, [loadRow, tmdbConfigured]);

  const heroItems =
    (rows.trending_movies?.items?.length ? rows.trending_movies.items : undefined) ??
    rows.trending_anime?.items ??
    [];
  const heroLoading =
    (rows.trending_anime?.loading ?? true) && (rows.trending_movies?.loading ?? false);

  const displayedRows = HOME_ROWS.filter((r) => !r.tmdbOnly || tmdbConfigured);

  return (
    <div className="relative min-h-full pb-12">
      {/* Solid sticky top header for mobile/tablet actions (never overlaps content) */}
      <header className="sticky top-0 z-20 flex items-center justify-between border-b border-[#2A3342]/60 bg-[#090B10]/95 px-4 pb-3 pt-[calc(0.75rem+env(safe-area-inset-top))] backdrop-blur-md sm:px-6 lg:hidden">
        <div className="flex items-center gap-2.5">
          <img
            src={anisereIcon}
            alt="AniSere"
            className="h-7 w-7 shrink-0 rounded-lg object-cover shadow-sm"
          />
          <span className="text-lg font-extrabold tracking-tight text-[#F4F5F7]">AniSere</span>
        </div>
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            title="BDIX servers"
            aria-label="BDIX servers"
            onClick={() => setActiveTab('bdix')}
            className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342]/70 bg-[#141821] text-white hover:bg-[#1C2330]"
          >
            <HardDrive className="h-4.5 w-4.5" />
          </button>
          <button
            type="button"
            title="Downloads"
            aria-label="Downloads"
            onClick={() => pushOverlay({ type: 'downloads' })}
            className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342]/70 bg-[#141821] text-white hover:bg-[#1C2330]"
          >
            <DownloadCloud className="h-4.5 w-4.5" />
          </button>
          <button
            type="button"
            title="Torrents"
            aria-label="Torrents"
            onClick={() => setActiveTab('torrents')}
            className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342]/70 bg-[#141821] text-white hover:bg-[#1C2330]"
          >
            <Download className="h-4.5 w-4.5" />
          </button>
          <button
            type="button"
            title="Settings"
            aria-label="Settings"
            onClick={() => pushOverlay({ type: 'settings' })}
            className="flex h-9 w-9 items-center justify-center rounded-lg border border-[#2A3342]/70 bg-[#141821] text-white hover:bg-[#1C2330]"
          >
            <Settings className="h-4.5 w-4.5" />
          </button>
        </div>
      </header>

      <div className="relative">
        {/* Glassy highlighted search bar floating over Hero section */}
        <div className="pointer-events-none absolute inset-x-0 top-3 z-20 flex justify-center px-4 sm:top-4 sm:justify-end sm:px-6 lg:justify-center">
          <button
            type="button"
            onClick={() => setQuickSearchOpen(true)}
            aria-label="Open live search"
            className="pointer-events-auto flex w-full max-w-md items-center gap-2.5 rounded-2xl border border-white/25 bg-[#090B10]/55 px-4 py-2.5 text-left text-sm text-[#E4E7EC] shadow-[0_8px_32px_rgba(0,0,0,0.45)] backdrop-blur-md transition-all hover:border-[#FFB547]/75 hover:bg-[#090B10]/72 focus:border-[#FFB547] focus:outline-none focus:ring-2 focus:ring-[#FFB547]/40"
          >
            <Search className="h-4 w-4 shrink-0 text-[#FFB547]" />
            <span className="flex-1 truncate font-medium text-white/85">
              Search anime, movies, series, drama...
            </span>
            <kbd className="hidden rounded-md border border-white/20 bg-white/10 px-1.5 py-0.5 font-mono text-[10px] font-semibold text-white/75 sm:inline">
              Live
            </kbd>
          </button>
        </div>

        <HeroCarousel
          items={heroItems}
          loading={heroLoading}
          onWatch={openDetails}
          onDetails={openDetails}
        />
      </div>

      <TmdbNotice />
      <ContinueWatchingRow />

      <div className="mt-2 space-y-1">
        {displayedRows.map((row) => {
          const state = rows[row.id] ?? { items: [], loading: true, error: null };
          return (
            <MediaSection
              key={row.id}
              title={row.title}
              items={state.items}
              loading={state.loading}
              error={state.error}
              onRetry={() => void loadRow(row)}
              onTap={openDetails}
            />
          );
        })}
      </div>
    </div>
  );
}
