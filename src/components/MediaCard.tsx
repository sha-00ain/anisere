import React from 'react';
import { Star } from 'lucide-react';
import { MEDIA_TYPE_LABEL, type MediaModel } from '../types/media';
import { NetworkPoster } from './NetworkPoster';

interface MediaCardProps {
  media: MediaModel;
  onTap: (media: MediaModel) => void;
  className?: string;
}

export function MediaCard({ media, onTap, className = '' }: MediaCardProps) {
  const subtitle = [media.year ? String(media.year) : null, MEDIA_TYPE_LABEL[media.type]]
    .filter(Boolean)
    .join(' · ');

  return (
    <button
      type="button"
      onClick={() => onTap(media)}
      className={`group flex w-[138px] shrink-0 flex-col text-left focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#E5484D] sm:w-[148px] ${className}`}
    >
      <div className="relative aspect-[2/3] w-full overflow-hidden rounded-xl border border-[#2A3342]/70 bg-[#141821] transition-transform duration-200 group-hover:scale-[1.02]">
        <NetworkPoster url={media.posterUrl} alt={media.title} />
        {media.rating > 0 && (
          <div className="absolute right-1.5 top-1.5 flex items-center gap-0.5 rounded-md bg-black/75 px-1.5 py-0.5 text-[11px] font-semibold text-[#F4F5F7] tabular-nums backdrop-blur-sm">
            <Star className="h-3 w-3 fill-[#FFB547] text-[#FFB547]" />
            <span>{media.rating.toFixed(1)}</span>
          </div>
        )}
      </div>
      <div className="mt-2 line-clamp-2 text-[13px] font-semibold leading-snug text-[#F4F5F7] group-hover:text-white">
        {media.title}
      </div>
      <div className="mt-0.5 truncate text-[11px] text-[#9AA4B2] tabular-nums">{subtitle}</div>
    </button>
  );
}
