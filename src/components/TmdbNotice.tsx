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
<<<<<<< HEAD
        <span className="font-semibold text-[#F4F5F7]">TMDB key not present in this build.</span>{' '}
        Anime, TV series, Live TV, BDIX, extraction &amp; torrent search are active right away.
        Rebuild via GitHub Actions with your{' '}
        <code className="rounded bg-[#1C2330] px-1.5 py-0.5 font-mono text-[11px] text-[#F4F5F7]">
          TMDB_API_KEY
        </code>{' '}
        secret to unlock movies and regional dramas.
=======
        {backendAvailable ? (
          <>
            <span className="font-semibold text-[#F4F5F7]">
              TMDB is not configured on the server.
            </span>{' '}
            Anime (AniList, Jikan, Kitsu) and TV series fallback (TVmaze) work right away. Set{' '}
            <code className="rounded bg-[#1C2330] px-1.5 py-0.5 font-mono text-[11px] text-[#F4F5F7]">
              TMDB_API_KEY
            </code>{' '}
            in the server environment to enable movies, full series episodes, and regional dramas.
          </>
        ) : (
          <>
            <span className="font-semibold text-[#F4F5F7]">Standalone mode active.</span> Anime
            (AniList, Jikan, Kitsu), TV series (TVmaze), and Live TV work directly on your device.
            Optionally add an AniSere server URL in{' '}
            <span className="font-semibold text-[#F4F5F7]">Settings</span> to enable movies, dramas,
            BDIX proxy, and server extraction.
          </>
        )}
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
      </div>
    </div>
  );
}
