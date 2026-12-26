import React from 'react';
import { KeyRound } from 'lucide-react';
import { useApp } from '../context/AppContext';

export function TmdbNotice() {
  const { tmdbConfigured } = useApp();
  if (tmdbConfigured) return null;

  return (
    <div className="mx-4 mt-3 flex items-start gap-3 rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-3 text-xs text-[#9AA4B2] sm:mx-6">
      <KeyRound className="mt-0.5 h-4 w-4 shrink-0 text-[#FFB547]" />
      <div className="leading-relaxed">
        <span className="font-semibold text-[#F4F5F7]">TMDB key not present in this build.</span>{' '}
        Anime, TV series, Live TV, BDIX, extraction &amp; torrent search are active right away.
        Rebuild via GitHub Actions with your{' '}
        <code className="rounded bg-[#1C2330] px-1.5 py-0.5 font-mono text-[11px] text-[#F4F5F7]">
          TMDB_API_KEY
        </code>{' '}
        secret to unlock movies and regional dramas.
      </div>
    </div>
  );
}
