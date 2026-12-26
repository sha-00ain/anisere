import React, { useCallback, useEffect, useState } from 'react';
import { RefreshCw } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { MediaApi, MissingApiKeyError } from '../services/api';
import type { MediaModel } from '../types/media';
import { mediaUid } from '../types/media';
import { MediaCard } from './MediaCard';
import { MediaSection } from './MediaSection';
import { TmdbNotice } from './TmdbNotice';

interface DramaCountry {
  code: string;
  label: string;
  title: string;
}

const COUNTRIES: DramaCountry[] = [
  { code: 'KR', label: 'K-Drama', title: 'Korean Drama' },
  { code: 'CN', label: 'C-Drama', title: 'Chinese Drama' },
  { code: 'JP', label: 'J-Drama', title: 'Japanese Drama' },
  { code: 'TH', label: 'Thai', title: 'Thai Drama' },
  { code: 'TR', label: 'Turkish', title: 'Turkish Drama' },
  { code: 'PK', label: 'P-Drama', title: 'Pakistani Drama' },
  { code: 'IN', label: 'Indian', title: 'Indian Drama' },
];

interface CountryState {
  items: MediaModel[];
  loading: boolean;
  error: string | null;
}

export function DramaScreen() {
  const { openDetails } = useApp();
  const [selected, setSelected] = useState<string | null>(null);
  const [data, setData] = useState<Record<string, CountryState>>({});

  const loadCountry = useCallback(async (code: string) => {
    setData((prev) => ({ ...prev, [code]: { items: [], loading: true, error: null } }));
    try {
      const items = await MediaApi.discoverDrama(code);
      setData((prev) => ({ ...prev, [code]: { items, loading: false, error: null } }));
    } catch (err) {
      const msg =
        err instanceof MissingApiKeyError
          ? 'TMDB key not included in this build. Rebuild via GitHub Actions with TMDB_API_KEY secret.'
          : err instanceof Error
            ? err.message
            : 'Failed to load dramas.';
      setData((prev) => ({ ...prev, [code]: { items: [], loading: false, error: msg } }));
    }
  }, []);

  useEffect(() => {
    if (selected) {
      if (!data[selected]) void loadCountry(selected);
    } else {
      COUNTRIES.forEach((c) => {
        if (!data[c.code]) void loadCountry(c.code);
      });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selected, loadCountry]);

  const selectedState = selected ? data[selected] : null;

  return (
    <div className="min-h-full pb-12">
      <header className="border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Drama</h1>
      </header>

      <TmdbNotice />

      <div className="no-scrollbar flex items-center gap-2 overflow-x-auto px-4 py-3 sm:px-6">
        <button
          type="button"
          onClick={() => setSelected(null)}
          className={`whitespace-nowrap shrink-0 rounded-xl border px-3.5 py-1.5 text-xs font-semibold transition-colors ${
            selected === null
              ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#F4F5F7]'
              : 'border-[#2A3342] bg-[#1C2330] text-[#9AA4B2] hover:text-[#F4F5F7]'
          }`}
        >
          All
        </button>
        {COUNTRIES.map((c) => (
          <button
            key={c.code}
            type="button"
            onClick={() => setSelected(c.code)}
            className={`whitespace-nowrap shrink-0 rounded-xl border px-3.5 py-1.5 text-xs font-semibold transition-colors ${
              selected === c.code
                ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#F4F5F7]'
                : 'border-[#2A3342] bg-[#1C2330] text-[#9AA4B2] hover:text-[#F4F5F7]'
            }`}
          >
            {c.label}
          </button>
        ))}
      </div>

      {selected === null ? (
        <div className="space-y-1">
          {COUNTRIES.map((c) => {
            const st = data[c.code] ?? { items: [], loading: true, error: null };
            return (
              <MediaSection
                key={c.code}
                title={c.title}
                items={st.items}
                loading={st.loading}
                error={st.error}
                onRetry={() => void loadCountry(c.code)}
                onTap={openDetails}
              />
            );
          })}
        </div>
      ) : selectedState?.loading ? (
        <div className="flex justify-center py-20">
          <div className="h-8 w-8 animate-spin rounded-full border-2 border-[#2A3342] border-t-[#FFB547]" />
        </div>
      ) : selectedState?.error ? (
        <div className="mx-4 mt-4 flex items-center justify-between gap-4 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-4 text-sm text-[#9AA4B2] sm:mx-6">
          <span>{selectedState.error}</span>
          <button
            type="button"
            onClick={() => void loadCountry(selected)}
            className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7]"
          >
            <RefreshCw className="h-3.5 w-3.5" />
            Retry
          </button>
        </div>
      ) : (
        <div className="grid grid-cols-2 gap-4 px-4 pt-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 xl:grid-cols-7 sm:px-6">
          {(selectedState?.items ?? []).map((media) => (
            <MediaCard
              key={mediaUid(media)}
              media={media}
              onTap={openDetails}
              className="!w-full"
            />
          ))}
        </div>
      )}
    </div>
  );
}
