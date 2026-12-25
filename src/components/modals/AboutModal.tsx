import React, { useEffect } from 'react';
import { ExternalLink, LifeBuoy, X } from 'lucide-react';
import { AETHRYON_BRAND, getCurrentAusLinks, openSafeExternalUrl } from '../../services/ausLinks';

interface AboutModalProps {
  appVersion: string;
  onClose: () => void;
  onToast?: (msg: string) => void;
}

export function AboutModal({ appVersion, onClose, onToast }: AboutModalProps) {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);

  const openAusLink = (which: 'get_in_touch_url' | 'support_url') => {
    const links = getCurrentAusLinks();
    const ok = openSafeExternalUrl(links[which]);
    if (!ok && onToast) {
      onToast('Could not open external link.');
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      aria-labelledby="about-dialog-title"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-md rounded-3xl border border-[#2A3342] bg-[#141821] p-6 text-center shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <button
          type="button"
          onClick={onClose}
          aria-label="Close About dialog"
          className="absolute right-4 top-4 flex h-9 w-9 items-center justify-center rounded-xl text-[#9AA4B2] transition-colors hover:bg-[#1C2330] hover:text-[#F4F5F7]"
        >
          <X className="h-5 w-5" />
        </button>

        <h2
          id="about-dialog-title"
          className="text-lg font-extrabold tracking-tight text-[#F4F5F7]"
        >
          About AniSere
        </h2>
        <p className="mt-1 text-xs text-[#9AA4B2]">
          Anime, movies, series, Live TV &amp; offline streaming
        </p>

        <div className="mt-5 rounded-2xl border border-[#2A3342] bg-[#090B10] px-5 py-5">
          <div className="mx-auto flex w-fit items-center justify-center rounded-2xl bg-white px-5 py-3 shadow-sm">
            <img
              src={AETHRYON_BRAND.logoUrl}
              alt={`${AETHRYON_BRAND.companyName} logo`}
              className="h-20 w-auto object-contain"
            />
          </div>

          <div className="mt-4 space-y-3">
            <div>
              <div className="text-[10px] font-bold uppercase tracking-[0.16em] text-[#9AA4B2]">
                DEVELOPED BY
              </div>
              <div className="mt-0.5 text-sm font-bold text-[#F4F5F7]">
                {AETHRYON_BRAND.companyName}
              </div>
            </div>

            <div className="mx-auto h-px w-16 bg-[#2A3342]" />

            <div>
              <div className="text-[10px] font-bold uppercase tracking-[0.16em] text-[#9AA4B2]">
                DEVELOPER
              </div>
              <div className="mt-0.5 space-y-0.5">
                {AETHRYON_BRAND.developers.map((dev) => (
                  <div key={dev.name} className="text-sm font-semibold text-[#F4F5F7]">
                    {dev.name}
                  </div>
                ))}
              </div>
            </div>

            <div className="pt-1 text-xs font-medium text-[#9AA4B2] tabular-nums">
              Application Version:{' '}
              <span className="font-semibold text-[#F4F5F7]">{appVersion}</span>
            </div>
          </div>
        </div>

        <div className="mt-5 flex flex-wrap items-center justify-center gap-2.5">
          <button
            type="button"
            onClick={() => openAusLink('get_in_touch_url')}
            className="inline-flex flex-1 items-center justify-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#090B10] px-4 py-2.5 text-xs font-bold text-[#F4F5F7] transition-colors hover:border-[#9AA4B2] hover:bg-[#1C2330]"
          >
            <ExternalLink className="h-3.5 w-3.5" />
            Get In Touch
          </button>
          <button
            type="button"
            onClick={() => openAusLink('support_url')}
            className="inline-flex flex-1 items-center justify-center gap-1.5 rounded-xl border border-[#FFB547]/50 bg-[#FFB547]/15 px-4 py-2.5 text-xs font-bold text-[#FFB547] transition-colors hover:bg-[#FFB547]/25"
          >
            <LifeBuoy className="h-3.5 w-3.5" />
            Support
          </button>
        </div>

        <button
          type="button"
          onClick={onClose}
          className="mt-3 w-full rounded-xl bg-[#1C2330] px-4 py-2.5 text-xs font-bold text-[#F4F5F7] transition-colors hover:bg-[#2A3342]"
        >
          Close
        </button>
      </div>
    </div>
  );
}
