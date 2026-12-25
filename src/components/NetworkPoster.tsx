import React, { useState } from 'react';
import { Film } from 'lucide-react';

interface NetworkPosterProps {
  url?: string | null;
  alt: string;
  fit?: 'cover' | 'contain';
  className?: string;
}

export function NetworkPoster({ url, alt, fit = 'cover', className = '' }: NetworkPosterProps) {
  const [failed, setFailed] = useState(false);

  if (!url || failed) {
    return (
      <div
        className={`flex h-full w-full items-center justify-center bg-gradient-to-br from-[#1C2330] to-[#11151E] text-[#9AA4B2] ${className}`}
        aria-label={alt}
      >
        <Film className="h-7 w-7 opacity-40" />
      </div>
    );
  }

  return (
    <img
      src={url}
      alt={alt}
      loading="lazy"
      decoding="async"
      referrerPolicy="no-referrer"
      onError={() => setFailed(true)}
      className={`h-full w-full ${fit === 'contain' ? 'object-contain' : 'object-cover'} ${className}`}
    />
  );
}
