import React, { useRef, useState } from 'react';
import { ChevronLeft, ChevronRight, RefreshCw } from 'lucide-react';
import type { MediaModel } from '../types/media';
import { mediaUid } from '../types/media';
import { MediaCard } from './MediaCard';

interface MediaSectionProps {
  title: string;
  items: MediaModel[];
  loading?: boolean;
  error?: string | null;
  onRetry?: () => void;
  onTap: (media: MediaModel) => void;
}

export function MediaSection({
  title,
  items,
  loading = false,
  error = null,
  onRetry,
  onTap,
}: MediaSectionProps) {
  const scrollerRef = useRef<HTMLDivElement | null>(null);
  const [canLeft, setCanLeft] = useState(false);
  const [canRight, setCanRight] = useState(true);

  const updateScroll = () => {
    const el = scrollerRef.current;
    if (!el) return;
    setCanLeft(el.scrollLeft > 8);
    setCanRight(el.scrollLeft + el.clientWidth < el.scrollWidth - 8);
  };

  const scrollBy = (delta: number) => {
    scrollerRef.current?.scrollBy({ left: delta, behavior: 'smooth' });
  };

  return (
    <section className="px-4 py-4 sm:px-6">
      <div className="mb-3 flex items-center justify-between gap-4">
        <h2 className="text-lg font-bold tracking-tight text-[#F4F5F7]">{title}</h2>
        {!loading && !error && items.length > 0 && (
          <div className="hidden items-center gap-1 sm:flex">
            <button
              type="button"
              onClick={() => scrollBy(-520)}
              disabled={!canLeft}
              aria-label={`Scroll ${title} left`}
              className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#2A3342] bg-[#141821] text-[#F4F5F7] transition-colors hover:bg-[#1C2330] disabled:opacity-30"
            >
              <ChevronLeft className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={() => scrollBy(520)}
              disabled={!canRight}
              aria-label={`Scroll ${title} right`}
              className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#2A3342] bg-[#141821] text-[#F4F5F7] transition-colors hover:bg-[#1C2330] disabled:opacity-30"
            >
              <ChevronRight className="h-4 w-4" />
            </button>
          </div>
        )}
      </div>

      {loading ? (
        <div className="no-scrollbar flex gap-3 overflow-hidden">
          {Array.from({ length: 8 }).map((_, i) => (
            <div key={i} className="w-[138px] shrink-0 sm:w-[148px]">
              <div className="aspect-[2/3] w-full animate-pulse rounded-xl bg-[#141821]" />
              <div className="mt-2 h-3.5 w-3/4 animate-pulse rounded bg-[#141821]" />
              <div className="mt-1.5 h-3 w-1/2 animate-pulse rounded bg-[#141821]" />
            </div>
          ))}
        </div>
      ) : error ? (
        <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-3 text-sm text-[#9AA4B2]">
          <span>{error}</span>
          {onRetry && (
            <button
              type="button"
              onClick={onRetry}
              className="inline-flex items-center gap-1.5 rounded-lg border border-[#2A3342] bg-[#1C2330] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:border-[#E5484D]"
            >
              <RefreshCw className="h-3.5 w-3.5" />
              Retry
            </button>
          )}
        </div>
      ) : items.length === 0 ? (
        <div className="text-sm text-[#9AA4B2]">No titles found.</div>
      ) : (
        <div
          ref={scrollerRef}
          onScroll={updateScroll}
          data-no-tab-swipe="true"
          className="no-scrollbar flex gap-3 overflow-x-auto pb-1"
        >
          {items.map((media) => (
            <MediaCard key={mediaUid(media)} media={media} onTap={onTap} />
          ))}
        </div>
      )}
    </section>
  );
}
