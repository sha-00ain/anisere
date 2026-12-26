import React, { useEffect, useState } from 'react';
import {
  ArrowLeft,
  ChevronDown,
  ChevronUp,
  Copy,
  Globe,
  Search,
  Tv,
  X,
  Zap,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import type { ProviderCatalogItem } from '../types/models';

const FILTERS: Array<[string, string]> = [
  ['all', 'All sources'],
  ['api', 'API'],
  ['embed', 'Embed'],
  ['scraping', 'Page based'],
  ['Live TV', 'Live TV'],
  ['Metadata', 'Metadata'],
];

function categoryOf(kind: string): string {
  if (kind === 'metadata-api') return 'METADATA';
  if (kind === 'm3u') return 'LIVE TV';
  const parts: string[] = [];
  if (kind.includes('api')) parts.push('API');
  if (kind.includes('embed')) parts.push('EMBED');
  if (kind.includes('scrap')) parts.push('PAGE');
  if (kind.includes('m3u')) parts.push('PLAYLIST');
  return parts.length ? parts.join(' · ') : kind.toUpperCase();
}

export function ProviderDirectoryScreen({ onBack }: { onBack: () => void }) {
  const { showToast } = useApp();
  const [providers, setProviders] = useState<ProviderCatalogItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [filter, setFilter] = useState('all');
  const [query, setQuery] = useState('');
  const [openId, setOpenId] = useState<string | null>(null);

  useEffect(() => {
    fetch('/assets/provider_catalog.json')
      .then((r) => r.json())
      .then((data: { providers?: ProviderCatalogItem[] }) => {
        setProviders(data.providers ?? []);
        setLoading(false);
      })
      .catch(() => setLoading(false));
  }, []);

  const filtered = providers.filter((item) => {
    const kind = item.kind || '';
    if (filter === 'Metadata' && kind !== 'metadata-api') return false;
    if (filter === 'Live TV' && kind !== 'm3u') return false;
    if (
      filter !== 'all' &&
      filter !== 'Metadata' &&
      filter !== 'Live TV' &&
      !kind.split('-').includes(filter.toLowerCase())
    ) {
      return false;
    }
    if (!query.trim()) return true;
    const hay = [item.name, item.id, item.base, item.state, ...(item.related ?? [])]
      .join(' ')
      .toLowerCase();
    return hay.includes(query.trim().toLowerCase());
  });

  const copyText = async (text: string) => {
    try {
      await navigator.clipboard.writeText(text);
      showToast('Endpoint copied.');
    } catch {
      showToast('Could not copy.');
    }
  };

  return (
    <div className="min-h-full bg-[#090B10] pb-12">
      <header className="flex items-center justify-between border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <div className="flex items-center gap-3">
          <button
            type="button"
            onClick={onBack}
            aria-label="Back"
            className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
          >
            <ArrowLeft className="h-5 w-5" />
          </button>
          <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Source library</h1>
        </div>
      </header>

      <div className="mx-auto max-w-4xl px-4 py-5 sm:px-6">
        <div className="rounded-2xl border border-[#2A3342] bg-gradient-to-br from-[#38212A] via-[#1A202B] to-[#171B24] p-5 sm:p-6">
          <div className="flex items-center gap-1.5 text-[11px] font-extrabold tracking-widest text-[#FFB547]">
            <Zap className="h-3.5 w-3.5" />
            DISCOVER SOURCES
          </div>
          <h2 className="mt-2 text-2xl font-extrabold leading-tight text-[#F4F5F7]">
            One library. Multiple ways to watch.
          </h2>
          <p className="mt-1.5 text-xs text-[#9AA4B2] tabular-nums">
            {providers.length} provider references · searchable integration catalog
          </p>
          <div className="mt-4 flex items-center gap-2.5 rounded-xl border border-[#2A3342] bg-[#090B10]/70 px-3 py-2.5 focus-within:border-[#E5484D]">
            <Search className="h-4 w-4 text-[#9AA4B2]" />
            <input
              type="text"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search providers, hosts or endpoints"
              className="w-full bg-transparent text-sm text-[#F4F5F7] placeholder:text-[#9AA4B2] focus:outline-none"
            />
            {query && (
              <button
                type="button"
                onClick={() => setQuery('')}
                className="text-[#9AA4B2] hover:text-[#F4F5F7]"
              >
                <X className="h-4 w-4" />
              </button>
            )}
          </div>
        </div>

        <div className="no-scrollbar mt-4 flex gap-2 overflow-x-auto pb-1">
          {FILTERS.map(([val, label]) => (
            <button
              key={val}
              type="button"
              onClick={() => setFilter(val)}
              className={`whitespace-nowrap shrink-0 rounded-xl border px-3.5 py-1.5 text-xs font-semibold transition-colors ${
                filter === val
                  ? 'border-[#E5484D] bg-[#E5484D]/20 text-[#F4F5F7]'
                  : 'border-[#2A3342] bg-[#1C2330] text-[#9AA4B2] hover:text-[#F4F5F7]'
              }`}
            >
              {label}
            </button>
          ))}
        </div>

        {loading ? (
          <div className="py-16 text-center text-sm text-[#9AA4B2]">Loading catalog...</div>
        ) : filtered.length === 0 ? (
          <div className="py-16 text-center text-sm text-[#9AA4B2]">No matching sources found.</div>
        ) : (
          <div className="mt-4 space-y-2.5">
            {filtered.map((item) => {
              const isOpen = openId === item.id;
              const urls = [item.base, ...(item.related ?? [])].filter(Boolean);
              const integrated =
                item.state === 'integrated-existing' ||
                item.state === 'integrated-live-tv' ||
                item.state === 'existing-bdix-reference-preserved';
              return (
                <div
                  key={item.id}
                  className="overflow-hidden rounded-2xl border border-[#2A3342] bg-[#141821]"
                >
                  <button
                    type="button"
                    onClick={() => setOpenId(isOpen ? null : item.id)}
                    className="flex w-full items-center gap-3.5 px-4 py-3 text-left hover:bg-[#1C2330]"
                  >
                    <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#1C2330] text-[#FFB547]">
                      {item.kind === 'm3u' ? (
                        <Tv className="h-5 w-5" />
                      ) : (
                        <Globe className="h-5 w-5" />
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-sm font-bold text-[#F4F5F7]">{item.name}</div>
                      <div className="mt-0.5 truncate text-[11px] text-[#9AA4B2]">
                        <span className="font-bold text-[#FFB547]">{categoryOf(item.kind)}</span> ·{' '}
                        <span className={integrated ? 'text-[#FFB547]' : 'text-[#9AA4B2]'}>
                          {item.state.replace(/-/g, ' ')}
                        </span>
                      </div>
                    </div>
                    {isOpen ? (
                      <ChevronUp className="h-4 w-4 text-[#9AA4B2]" />
                    ) : (
                      <ChevronDown className="h-4 w-4 text-[#9AA4B2]" />
                    )}
                  </button>
                  {isOpen && (
                    <div className="space-y-2 border-t border-[#2A3342] px-4 py-3">
                      {urls.map((url) => (
                        <div
                          key={url}
                          className="flex items-center justify-between gap-2 rounded-lg bg-[#090B10] px-3 py-2"
                        >
                          <span className="truncate font-mono text-[11px] text-[#9AA4B2]">
                            {url}
                          </span>
                          <button
                            type="button"
                            onClick={() => void copyText(url)}
                            aria-label="Copy endpoint"
                            className="shrink-0 text-[#9AA4B2] hover:text-[#F4F5F7]"
                          >
                            <Copy className="h-3.5 w-3.5" />
                          </button>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}

        <p className="mt-6 text-xs leading-relaxed text-[#9AA4B2]">
          Catalog entries are not automatically playable. Some providers need an authorized account,
          documented API contract, episode resolver or provider-owned embed page. No proxy, DRM
          bypass or undocumented authentication is assumed.
        </p>
      </div>
    </div>
  );
}
