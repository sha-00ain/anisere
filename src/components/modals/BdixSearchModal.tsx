import React, { useEffect, useState } from 'react';
import { ExternalLink, HardDrive, Loader2, Play, RefreshCw, Search, X } from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { BdixApi } from '../../services/api';
import { baseTitle, type MediaModel } from '../../types/media';
import type { BdixMatch } from '../../types/models';

interface BdixSearchModalProps {
  media: MediaModel;
  onClose: () => void;
}

export function BdixSearchModal({ media, onClose }: BdixSearchModalProps) {
  const { bdixServers, openDirectPlayer, setActiveTab, showToast } = useApp();
  const [searching, setSearching] = useState(false);
  const [matches, setMatches] = useState<BdixMatch[]>([]);
  const [searchedServers, setSearchedServers] = useState(0);
  const [error, setError] = useState<string | null>(null);

  const enabledServers = bdixServers.filter((s) => s.enabled);

  const runSearch = async () => {
    if (enabledServers.length === 0) {
      setError('No enabled BDIX servers found. Add or enable servers in the BDIX tab first.');
      return;
    }
    setSearching(true);
    setError(null);
    setMatches([]);
    try {
      const res = await BdixApi.search({
        servers: enabledServers,
        title: baseTitle(media.title),
        altTitles: media.altTitles,
        year: media.year,
        type: media.type,
        season: media.seasonNumber,
        episode: media.episodeNumber,
      });
      setSearchedServers(res.searchedServers);
      setMatches(res.matches);
      if (res.matches.length === 0) {
        setError(
          `No matching files found across ${res.searchedServers} enabled server${res.searchedServers === 1 ? '' : 's'}.`
        );
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'BDIX search failed.');
    } finally {
      setSearching(false);
    }
  };

  useEffect(() => {
    void runSearch();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const playMatch = (match: BdixMatch) => {
    onClose();
    openDirectPlayer({
      url: BdixApi.streamProxyUrl(match.url),
      title: match.title,
      isLive: false,
      isEmbed: false,
      media,
    });
    showToast(`Playing from ${match.serverName}`);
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
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#E5484D]/15 text-[#E5484D]">
              <HardDrive className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">BDIX deep search</h2>
              <p className="line-clamp-1 text-xs text-[#9AA4B2]">
                Crawling nested folders for “{baseTitle(media.title)}”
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

        <div className="flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-xs text-[#9AA4B2] tabular-nums">
              {searching
                ? `Searching ${enabledServers.length} enabled server${enabledServers.length === 1 ? '' : 's'} recursively...`
                : `Found ${matches.length} result${matches.length === 1 ? '' : 's'}${searchedServers ? ` across ${searchedServers} server${searchedServers === 1 ? '' : 's'}` : ''}`}
            </span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => void runSearch()}
                disabled={searching}
                className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#9AA4B2] disabled:opacity-50"
              >
                <RefreshCw className={`h-3.5 w-3.5 ${searching ? 'animate-spin' : ''}`} />
                Rescan
              </button>
              <button
                type="button"
                onClick={() => {
                  onClose();
                  setActiveTab('bdix');
                }}
                className="rounded-lg border border-[#2A3342] px-3 py-1.5 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
              >
                Manage servers
              </button>
            </div>
          </div>

          {searching && (
            <div className="flex flex-col items-center justify-center gap-2 py-12 text-[#9AA4B2]">
              <Loader2 className="h-7 w-7 animate-spin text-[#E5484D]" />
              <p className="text-xs">Scanning nested directories and Jellyfin/Emby libraries...</p>
            </div>
          )}

          {!searching && error && (
            <div className="rounded-xl border border-[#2A3342] bg-[#090B10] p-6 text-center">
              <Search className="mx-auto h-7 w-7 text-[#9AA4B2]" />
              <p className="mt-2 text-xs leading-relaxed text-[#9AA4B2]">{error}</p>
            </div>
          )}

          {!searching && matches.length > 0 && (
            <div className="space-y-2.5">
              {matches.map((m) => (
                <div
                  key={m.url}
                  className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-[#2A3342] bg-[#090B10] p-3.5"
                >
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-sm font-bold text-[#F4F5F7]">{m.title}</div>
                    <div className="mt-0.5 truncate text-xs text-[#9AA4B2]">
                      {m.serverName} · {m.pathLabel}
                    </div>
                  </div>
                  <div className="flex shrink-0 items-center gap-2">
                    <a
                      href={m.url}
                      target="_blank"
                      rel="noopener noreferrer"
                      title="Open raw server link"
                      className="rounded-lg border border-[#2A3342] bg-[#141821] p-2 text-[#9AA4B2] hover:text-[#F4F5F7]"
                    >
                      <ExternalLink className="h-3.5 w-3.5" />
                    </a>
                    <button
                      type="button"
                      onClick={() => playMatch(m)}
                      className="inline-flex items-center gap-1.5 rounded-lg bg-[#E5484D] px-3.5 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
                    >
                      <Play className="h-3.5 w-3.5 fill-current" />
                      Play
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
