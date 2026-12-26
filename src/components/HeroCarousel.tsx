import React, { useCallback, useEffect, useRef, useState } from 'react';
import { ChevronLeft, ChevronRight, Info, Play } from 'lucide-react';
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
  const touchStartXRef = useRef<number | null>(null);
  const touchStartYRef = useRef<number | null>(null);

  const goPrev = useCallback(() => {
    if (slides.length < 2) return;
    setPage((p) => (p - 1 + slides.length) % slides.length);
  }, [slides.length]);

  const goNext = useCallback(() => {
    if (slides.length < 2) return;
    setPage((p) => (p + 1) % slides.length);
  }, [slides.length]);

  useEffect(() => {
    if (slides.length < 2) return;
    const id = window.setInterval(() => {
      setPage((p) => (p + 1) % slides.length);
    }, 7000);
    return () => window.clearInterval(id);
  }, [slides.length, page]);

  const handleTouchStart = (e: React.TouchEvent) => {
    const t = e.touches[0];
    if (!t) return;
    touchStartXRef.current = t.clientX;
    touchStartYRef.current = t.clientY;
  };

  const handleTouchEnd = (e: React.TouchEvent) => {
    const startX = touchStartXRef.current;
    const startY = touchStartYRef.current;
    touchStartXRef.current = null;
    touchStartYRef.current = null;
    if (startX === null || startY === null || slides.length < 2) return;
    const t = e.changedTouches[0];
    if (!t) return;
    const dx = t.clientX - startX;
    const dy = t.clientY - startY;
    // Trigger slide change only on horizontal swipe
    if (Math.abs(dx) >= 44 && Math.abs(dx) > Math.abs(dy) * 1.2) {
      if (dx < 0) goNext();
      else goPrev();
    }
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (slides.length < 2) return;
    if (e.key === 'ArrowLeft') {
      e.preventDefault();
      e.stopPropagation();
      goPrev();
    } else if (e.key === 'ArrowRight') {
      e.preventDefault();
      e.stopPropagation();
      goNext();
    }
  };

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
    <div
      data-no-tab-swipe="true"
      className="group relative h-[360px] w-full select-none overflow-hidden bg-[#141821] touch-pan-y sm:h-[430px] lg:h-[460px]"
      onTouchStart={handleTouchStart}
      onTouchEnd={handleTouchEnd}
      onKeyDown={handleKeyDown}
      role="region"
      aria-roledescription="carousel"
      aria-label="Featured titles"
    >
      <NetworkPoster
        url={active.backdropUrl || active.posterUrl}
        alt={active.title}
        className="transition-opacity duration-500"
      />
      <div className="absolute inset-0 bg-gradient-to-t from-[#090B10] via-[#090B10]/45 to-transparent" />
      <div className="absolute inset-0 bg-gradient-to-r from-[#090B10]/90 via-[#090B10]/40 to-transparent" />

      {slides.length > 1 && (
        <>
          <button
            type="button"
            onClick={goPrev}
            aria-label="Previous slide"
            className="absolute left-3 top-1/2 z-10 flex h-10 w-10 -translate-y-1/2 items-center justify-center rounded-full border border-white/25 bg-black/45 text-white backdrop-blur-sm transition-colors hover:border-[#FFB547] hover:bg-black/75 focus:border-[#FFB547] focus:bg-black/80 sm:left-4 sm:h-11 sm:w-11"
          >
            <ChevronLeft className="h-5 w-5 sm:h-6 sm:w-6" />
          </button>
          <button
            type="button"
            onClick={goNext}
            aria-label="Next slide"
            className="absolute right-3 top-1/2 z-10 flex h-10 w-10 -translate-y-1/2 items-center justify-center rounded-full border border-white/25 bg-black/45 text-white backdrop-blur-sm transition-colors hover:border-[#FFB547] hover:bg-black/75 focus:border-[#FFB547] focus:bg-black/80 sm:right-4 sm:h-11 sm:w-11"
          >
            <ChevronRight className="h-5 w-5 sm:h-6 sm:w-6" />
          </button>
        </>
      )}

      <div className="absolute inset-x-0 bottom-0 flex items-end justify-between gap-6 px-12 pb-8 sm:px-16 sm:pb-9">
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
          <div className="flex items-center gap-1.5">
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
