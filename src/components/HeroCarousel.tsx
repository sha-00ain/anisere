import React, { useEffect, useState } from 'react';
import { Info, Play } from 'lucide-react';
import { MEDIA_TYPE_LABEL, type MediaModel } from '../types/media';
import { NetworkPoster } from './NetworkPoster';

interface HeroCarouselProps {
  items: MediaModel[];
  loading?: boolean;
  onWatch: (media: MediaModel) => void;
  onDetails: (media: MediaModel) => void;
}

export function HeroCarousel({ items, loading = false, onWatch, onDetails }: HeroCarouselProps) {
  const slides = items.slice(0, 6);
  const [page, setPage] = useState(0);

  useEffect(() => {
    if (slides.length < 2) return;
    const id = window.setInterval(() => {
      setPage((p) => (p + 1) % slides.length);
    }, 7000);
    return () => window.clearInterval(id);
  }, [slides.length]);

  if (loading) {
    return (
      <div className="flex h-[340px] w-full items-center justify-center bg-[#141821] sm:h-[420px]">
        <div className="h-8 w-8 animate-spin rounded-full border-2 border-[#2A3342] border-t-[#FFB547]" />
      </div>
    );
  }

  if (slides.length === 0) return null;
  const active = slides[page % slides.length];
  const meta = [
    MEDIA_TYPE_LABEL[active.type],
    active.year ? String(active.year) : null,
    active.rating > 0 ? `★ ${active.rating.toFixed(1)}` : null,
  ]
    .filter(Boolean)
    .join('  ·  ');

  return (
    <div className="relative h-[360px] w-full overflow-hidden bg-[#141821] sm:h-[430px] lg:h-[460px]">
      <NetworkPoster
        url={active.backdropUrl || active.posterUrl}
        alt={active.title}
        className="transition-opacity duration-500"
      />
      <div className="absolute inset-0 bg-gradient-to-t from-[#090B10] via-[#090B10]/45 to-transparent" />
      <div className="absolute inset-0 bg-gradient-to-r from-[#090B10]/90 via-[#090B10]/40 to-transparent" />

      <div className="absolute inset-x-0 bottom-0 flex items-end justify-between gap-6 px-5 pb-9 sm:px-8">
        <div className="max-w-xl">
          <div className="text-xs font-bold tracking-wide text-[#FFB547] tabular-nums">{meta}</div>
          <h1 className="mt-1.5 text-balance text-2xl font-extrabold leading-tight tracking-tight text-[#F4F5F7] sm:text-4xl">
            {active.title}
          </h1>
          {active.overview && (
            <p className="mt-2 line-clamp-2 max-w-lg text-sm leading-relaxed text-[#D0D5DD] sm:line-clamp-3">
              {active.overview}
            </p>
          )}
          <div className="mt-4 flex flex-wrap items-center gap-2.5">
            <button
              type="button"
              onClick={() => onWatch(active)}
              className="inline-flex items-center gap-2 whitespace-nowrap rounded-xl bg-[#E5484D] px-5 py-2.5 text-sm font-bold text-white transition-colors hover:bg-[#d63e43]"
            >
              <Play className="h-4 w-4 fill-current" />
              Watch now
            </button>
            <button
              type="button"
              onClick={() => onDetails(active)}
              className="inline-flex items-center gap-2 whitespace-nowrap rounded-xl border border-white/40 bg-black/25 px-4 py-2.5 text-sm font-semibold text-white backdrop-blur-sm transition-colors hover:bg-white/10"
            >
              <Info className="h-4 w-4" />
              Details
            </button>
          </div>
        </div>

        {slides.length > 1 && (
          <div className="hidden items-center gap-1.5 sm:flex">
            {slides.map((slide, idx) => (
              <button
                key={slide.sourceId}
                type="button"
                aria-label={`Show slide ${idx + 1}`}
                onClick={() => setPage(idx)}
                className={`h-1.5 rounded-full transition-all duration-200 ${
                  idx === page ? 'w-6 bg-[#E5484D]' : 'w-2 bg-white/35 hover:bg-white/60'
                }`}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
