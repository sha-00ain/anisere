import React, { useEffect, useState } from 'react';
import {
  ArrowLeft,
  Bookmark,
  Download,
  HardDrive,
  Heart,
  Link2,
  Play,
  Star,
  DownloadCloud,
  ChevronDown,
  ChevronUp,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { MediaApi } from '../services/api';
import {
  MEDIA_TYPE_LABEL,
  animeEpisodeMedia,
  mediaUid,
  tmdbEpisodeMedia,
  type MediaModel,
  type TmdbEpisode,
  type TmdbSeason,
} from '../types/media';
import { NetworkPoster } from './NetworkPoster';
import { BdixSearchModal } from './modals/BdixSearchModal';
import { DownloadOptionsModal } from './modals/DownloadOptionsModal';
import { StreamPickerModal } from './modals/StreamPickerModal';
import { TorrentSearchModal } from './modals/TorrentSearchModal';

interface DetailsScreenProps {
  media: MediaModel;
  onBack: () => void;
}

export function DetailsScreen({ media, onBack }: DetailsScreenProps) {
  const {
    openSourcePlayer,
    isFavorite,
    toggleFavorite,
    isInWatchlist,
    toggleWatchlist,
    openDetails,
    showToast,
  } = useApp();

  const [details, setDetails] = useState<MediaModel>(media);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [showStreamPicker, setShowStreamPicker] = useState(false);
  const [showDownloadModal, setShowDownloadModal] = useState(false);
  const [showTorrentModal, setShowTorrentModal] = useState(false);
  const [showBdixSearch, setShowBdixSearch] = useState(false);

  const [seasons, setSeasons] = useState<TmdbSeason[]>([]);
  const [openSeason, setOpenSeason] = useState<number | null>(null);
  const [episodesBySeason, setEpisodesBySeason] = useState<Record<number, TmdbEpisode[]>>({});
  const [loadingSeason, setLoadingSeason] = useState<number | null>(null);

  useEffect(() => {
    let active = true;
    setLoading(true);
    setError(null);
    MediaApi.details({ source: media.source, type: media.type, id: media.sourceId })
      .then((full) => {
        if (active) {
          setDetails(full);
          setLoading(false);
        }
      })
      .catch((err) => {
        if (active) {
          setError(err instanceof Error ? err.message : 'Could not load full details.');
          setLoading(false);
        }
      });

    if (media.type === 'series' && media.source === 'tmdb') {
      MediaApi.tmdbSeasons(media.sourceId)
        .then((list) => {
          if (active) setSeasons(list.filter((s) => s.seasonNumber >= 0));
        })
        .catch(() => {
          // ignore
        });
    }

    return () => {
      active = false;
    };
  }, [media]);

  const toggleSeason = async (seasonNumber: number) => {
    if (openSeason === seasonNumber) {
      setOpenSeason(null);
      return;
    }
    setOpenSeason(seasonNumber);
    if (episodesBySeason[seasonNumber]) return;
    setLoadingSeason(seasonNumber);
    try {
      const eps = await MediaApi.tmdbEpisodes(details.sourceId, seasonNumber);
      setEpisodesBySeason((prev) => ({ ...prev, [seasonNumber]: eps }));
    } catch {
      showToast('Could not load episodes for this season.');
    } finally {
      setLoadingSeason(null);
    }
  };

  const uid = mediaUid(details);
  const fav = isFavorite(uid);
  const saved = isInWatchlist(uid);
  const epCount = Math.min(100, Math.max(1, details.episodeCount ?? 12));

  return (
    <div className="min-h-full bg-[#090B10] pb-16">
      <div className="relative h-[260px] w-full overflow-hidden bg-[#141821] sm:h-[320px]">
        <NetworkPoster url={details.backdropUrl || details.posterUrl} alt={details.title} />
        <div className="absolute inset-0 bg-gradient-to-b from-black/50 via-black/25 to-[#090B10]" />
        <button
          type="button"
          onClick={onBack}
          aria-label="Back"
          className="absolute left-4 top-4 flex h-10 w-10 items-center justify-center rounded-xl bg-black/45 text-white backdrop-blur-sm transition-colors hover:bg-black/70"
        >
          <ArrowLeft className="h-5 w-5" />
        </button>
      </div>

      <div className="mx-auto max-w-5xl px-4 sm:px-6">
        <div className="-mt-12 relative z-10 flex flex-col gap-6 sm:flex-row sm:items-end">
          <div className="hidden h-48 w-32 shrink-0 overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821] shadow-xl sm:block">
            <NetworkPoster url={details.posterUrl} alt={details.title} />
          </div>
          <div className="min-w-0 flex-1 pb-1">
            <h1 className="text-balance text-2xl font-extrabold tracking-tight text-[#F4F5F7] sm:text-3xl">
              {details.title}
            </h1>
            <div className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-sm text-[#9AA4B2] tabular-nums">
              {details.rating > 0 && (
                <span className="inline-flex items-center gap-1 text-[#F4F5F7]">
                  <Star className="h-4 w-4 fill-[#FFB547] text-[#FFB547]" />
                  {details.rating.toFixed(1)}
                </span>
              )}
              {details.year && <span>{details.year}</span>}
              <span>{MEDIA_TYPE_LABEL[details.type]}</span>
              {details.episodeCount != null && <span>{details.episodeCount} episodes</span>}
              {details.status && <span>{details.status}</span>}
            </div>
            {details.genres.length > 0 && (
              <div className="mt-2 text-xs text-[#9AA4B2]">{details.genres.join(' · ')}</div>
            )}
          </div>
        </div>

        {loading && (
          <div className="mt-4 h-0.5 w-full overflow-hidden rounded bg-[#2A3342]">
            <div className="h-full w-1/3 animate-pulse bg-[#FFB547]" />
          </div>
        )}
        {error && (
          <p className="mt-4 text-xs text-[#9AA4B2]">Could not load full details: {error}</p>
        )}

        <div className="mt-6">
          <h2 className="text-base font-bold text-[#F4F5F7]">Overview</h2>
          <p className="mt-2 max-w-3xl text-sm leading-relaxed text-[#9AA4B2]">
            {details.overview || 'No overview available.'}
          </p>
        </div>

        <div className="mt-6">
          <h2 className="mb-3 text-base font-bold text-[#F4F5F7]">Watch</h2>
          <div className="flex flex-wrap gap-2">
            <button
              type="button"
              onClick={() => openSourcePlayer(details)}
              className="inline-flex items-center gap-2 rounded-xl bg-[#E5484D] px-5 py-2.5 text-sm font-bold text-white transition-colors hover:bg-[#d63e43]"
            >
              <Play className="h-4 w-4 fill-current" />
              Watch
            </button>
            <button
              type="button"
              onClick={() => setShowStreamPicker(true)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              <Link2 className="h-4 w-4" />
              Play a link
            </button>
            <button
              type="button"
              onClick={() => setShowBdixSearch(true)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:border-[#E5484D] hover:bg-[#1C2330]"
            >
              <HardDrive className="h-4 w-4 text-[#E5484D]" />
              BDIX
            </button>
            <button
              type="button"
              onClick={() => setShowTorrentModal(true)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:border-sky-400 hover:bg-[#1C2330]"
            >
              <DownloadCloud className="h-4 w-4 text-sky-400" />
              Torrent
            </button>
            <button
              type="button"
              onClick={() => setShowDownloadModal(true)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              <Download className="h-4 w-4" />
              Download
            </button>
            <button
              type="button"
              onClick={() => toggleFavorite(details)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              <Heart className={`h-4 w-4 ${fav ? 'fill-[#E5484D] text-[#E5484D]' : ''}`} />
              {fav ? 'Favorited' : 'Favorite'}
            </button>
            <button
              type="button"
              onClick={() => toggleWatchlist(details)}
              className="inline-flex items-center gap-2 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2.5 text-sm font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              <Bookmark className={`h-4 w-4 ${saved ? 'fill-[#FFB547] text-[#FFB547]' : ''}`} />
              {saved ? 'In Watchlist' : 'Watchlist'}
            </button>
          </div>
        </div>

        {/* TMDB Series Episodes */}
        {details.type === 'series' && details.source === 'tmdb' && seasons.length > 0 && (
          <div className="mt-8">
            <h2 className="mb-3 text-lg font-bold text-[#F4F5F7]">Episodes</h2>
            <div className="space-y-2">
              {seasons.map((season) => {
                const isOpen = openSeason === season.seasonNumber;
                const eps = episodesBySeason[season.seasonNumber] ?? [];
                return (
                  <div
                    key={season.id}
                    className="overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821]"
                  >
                    <button
                      type="button"
                      onClick={() => void toggleSeason(season.seasonNumber)}
                      className="flex w-full items-center justify-between px-4 py-3 text-left hover:bg-[#1C2330]"
                    >
                      <div>
                        <div className="text-sm font-bold text-[#F4F5F7]">{season.name}</div>
                        <div className="text-xs text-[#9AA4B2] tabular-nums">
                          {season.episodeCount} episodes
                        </div>
                      </div>
                      {isOpen ? (
                        <ChevronUp className="h-4 w-4 text-[#9AA4B2]" />
                      ) : (
                        <ChevronDown className="h-4 w-4 text-[#9AA4B2]" />
                      )}
                    </button>
                    {isOpen && (
                      <div className="border-t border-[#2A3342] divide-y divide-[#2A3342]/60">
                        {loadingSeason === season.seasonNumber ? (
                          <div className="px-4 py-4 text-xs text-[#9AA4B2]">
                            Loading episodes...
                          </div>
                        ) : (
                          eps.map((ep) => (
                            <button
                              key={ep.id}
                              type="button"
                              onClick={() =>
                                openSourcePlayer(
                                  tmdbEpisodeMedia(details, {
                                    season: season.seasonNumber,
                                    episode: ep.episodeNumber,
                                    episodeName: ep.name,
                                    overview: ep.overview,
                                    still: ep.stillUrl,
                                  })
                                )
                              }
                              className="flex w-full items-center gap-3 px-4 py-3 text-left transition-colors hover:bg-[#1C2330]"
                            >
                              <div className="h-14 w-24 shrink-0 overflow-hidden rounded-lg bg-[#090B10]">
                                <NetworkPoster url={ep.stillUrl} alt={ep.name} />
                              </div>
                              <div className="min-w-0 flex-1">
                                <div className="truncate text-sm font-semibold text-[#F4F5F7] tabular-nums">
                                  E{String(ep.episodeNumber).padStart(2, '0')} · {ep.name}
                                </div>
                                {ep.overview && (
                                  <div className="mt-0.5 line-clamp-2 text-xs text-[#9AA4B2]">
                                    {ep.overview}
                                  </div>
                                )}
                              </div>
                              <Play className="h-4 w-4 shrink-0 text-[#E5484D]" />
                            </button>
                          ))
                        )}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          </div>
        )}

        {/* Anime Episode Grid + Related Seasons / Spin-offs / Specials */}
        {details.type === 'anime' && (
          <div className="mt-8 space-y-6">
            {details.relations && details.relations.length > 0 && (
              <div>
                <h2 className="mb-3 text-lg font-bold text-[#F4F5F7]">
                  Seasons, Spin-offs & Specials
                </h2>
                <div className="flex gap-3 overflow-x-auto pb-2">
                  {details.relations.map((rel) => (
                    <button
                      key={`${rel.relationType}-${rel.media.sourceId}`}
                      type="button"
                      onClick={() => openDetails(rel.media)}
                      className="w-36 shrink-0 overflow-hidden rounded-xl border border-[#2A3342] bg-[#141821] text-left transition-colors hover:border-[#E5484D]"
                    >
                      <div className="h-24 w-full bg-[#090B10]">
                        <NetworkPoster url={rel.media.posterUrl} alt={rel.media.title} />
                      </div>
                      <div className="p-2.5">
                        <div className="text-[10px] font-bold uppercase text-[#FFB547]">
                          {rel.label}
                        </div>
                        <div className="mt-0.5 line-clamp-2 text-xs font-semibold text-[#F4F5F7]">
                          {rel.media.title}
                        </div>
                      </div>
                    </button>
                  ))}
                </div>
              </div>
            )}

            <div>
              <h2 className="text-lg font-bold text-[#F4F5F7]">Episodes</h2>
              <p className="mt-1 text-xs text-[#9AA4B2] tabular-nums">
                Available: {details.episodeCount ?? 12} episodes
              </p>
              <div className="mt-3 flex flex-wrap gap-2">
                {Array.from({ length: epCount }, (_, i) => i + 1).map((ep) => (
                  <button
                    key={ep}
                    type="button"
                    onClick={() => openSourcePlayer(animeEpisodeMedia(details, ep))}
                    className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3.5 py-2 text-xs font-semibold text-[#F4F5F7] tabular-nums transition-colors hover:border-[#E5484D] hover:bg-[#1C2330]"
                  >
                    <Play className="h-3 w-3 fill-current text-[#E5484D]" />
                    EP {ep}
                  </button>
                ))}
              </div>
            </div>
          </div>
        )}
      </div>

      {showStreamPicker && (
        <StreamPickerModal media={details} onClose={() => setShowStreamPicker(false)} />
      )}
      {showDownloadModal && (
        <DownloadOptionsModal media={details} onClose={() => setShowDownloadModal(false)} />
      )}
      {showTorrentModal && (
        <TorrentSearchModal media={details} onClose={() => setShowTorrentModal(false)} />
      )}
      {showBdixSearch && (
        <BdixSearchModal media={details} onClose={() => setShowBdixSearch(false)} />
      )}
    </div>
  );
}
