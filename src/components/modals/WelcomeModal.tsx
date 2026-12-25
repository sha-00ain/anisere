import React from 'react';
import { AETHRYON_BRAND } from '../../services/ausLinks';

interface WelcomeModalProps {
  appVersion: string;
  onGetStarted: () => void;
}

export function WelcomeModal({ appVersion, onGetStarted }: WelcomeModalProps) {
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      aria-labelledby="welcome-title"
    >
      <div className="w-full max-w-md rounded-3xl border border-[#2A3342] bg-[#141821] p-7 text-center shadow-2xl">
        <div className="inline-flex items-center rounded-full bg-[#E5484D]/15 px-3 py-1 text-[11px] font-bold uppercase tracking-wider text-[#E5484D]">
          Welcome!
        </div>

        <h1
          id="welcome-title"
          className="mt-3 text-xl font-extrabold tracking-tight text-[#F4F5F7] sm:text-2xl"
        >
          Thank You for Choosing Our App
        </h1>

        <p className="mt-3 text-sm leading-relaxed text-[#9AA4B2]">
          We&apos;re delighted to have you here! We hope you enjoy using the app and find it
          helpful. Your experience matters to us, and we&apos;d love to hear your thoughts after
          you&apos;ve had a chance to explore it.
        </p>

        {/* Official Aethryon Labs Branding */}
        <div className="mt-6 rounded-2xl border border-[#2A3342] bg-[#090B10] px-5 py-5">
          <div className="mx-auto flex w-fit items-center justify-center rounded-2xl bg-white px-5 py-3 shadow-sm">
            <img
              src={AETHRYON_BRAND.logoUrl}
              alt={`${AETHRYON_BRAND.companyName} logo`}
              className="h-16 w-auto object-contain sm:h-20"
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

            <div className="pt-1 text-[11px] font-medium text-[#9AA4B2] tabular-nums">
              Version {appVersion}
            </div>
          </div>
        </div>

        <button
          type="button"
          onClick={onGetStarted}
          className="mt-6 w-full rounded-xl bg-[#E5484D] px-6 py-3 text-sm font-bold text-white transition-colors hover:bg-[#d63e43]"
        >
          Get Started
        </button>
      </div>
    </div>
  );
}
