import React, { useState } from 'react';
import {
  ArrowLeft,
  Bug,
  ChevronRight,
  DownloadCloud,
  ExternalLink,
  HardDrive,
  Info,
  KeyRound,
  Layers,
  LifeBuoy,
  MessageSquarePlus,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { AETHRYON_BRAND, getCurrentAusLinks, openSafeExternalUrl } from '../services/ausLinks';
import { FeedbackModal } from './modals/FeedbackModal';

export function SettingsScreen({ onBack }: { onBack: () => void }) {
  const { appVersion, tmdbConfigured, clearBdixCaches, logs, clearLogs, pushOverlay, showToast } =
    useApp();
  const [showFeedback, setShowFeedback] = useState(false);

  const openAusLink = (which: 'get_in_touch_url' | 'support_url') => {
    const links = getCurrentAusLinks();
    const ok = openSafeExternalUrl(links[which]);
    if (!ok) {
      showToast('Could not open external link.');
    }
  };

  const copyLog = async () => {
    try {
      await navigator.clipboard.writeText(logs.join('\n'));
      showToast('Log copied.');
    } catch {
      showToast('Could not copy log.');
    }
  };

  return (
    <div className="min-h-full bg-[#090B10] pb-12">
      <header className="flex items-center justify-between gap-3 border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <div className="flex items-center gap-3">
          <button
            type="button"
            onClick={onBack}
            aria-label="Back"
            className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
          >
            <ArrowLeft className="h-5 w-5" />
          </button>
          <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Settings</h1>
        </div>
        <button
          type="button"
          onClick={() => openAusLink('support_url')}
          aria-label="Support"
          className="inline-flex items-center gap-1.5 rounded-xl border border-[#FFB547]/50 bg-[#FFB547]/15 px-3 py-1.5 text-xs font-bold text-[#FFB547] transition-colors hover:bg-[#FFB547]/25"
        >
          <LifeBuoy className="h-3.5 w-3.5" />
          Support
        </button>
      </header>

      <div className="mx-auto max-w-3xl divide-y divide-[#2A3342]/70 px-4 py-2 sm:px-6">
        <div className="flex items-center gap-4 py-4">
          <Info className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">Version</div>
            <div className="text-xs text-[#9AA4B2] tabular-nums">{appVersion}</div>
          </div>
        </div>

        <div className="flex items-center gap-4 py-4">
          <KeyRound className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">TMDB API key</div>
            <div className="text-xs text-[#9AA4B2]">
              {tmdbConfigured
                ? 'Configured via server environment variable (TMDB_API_KEY)'
                : 'Not set on server — set TMDB_API_KEY in .env to enable movies and regional dramas'}
            </div>
          </div>
        </div>

        <div className="flex items-center gap-4 py-4">
          <HardDrive className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">BDIX caches</div>
            <div className="text-xs text-[#9AA4B2]">
              Health probe results and cached server statuses
            </div>
          </div>
          <button
            type="button"
            onClick={clearBdixCaches}
            className="rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            Clear
          </button>
        </div>

        <button
          type="button"
          onClick={() => pushOverlay({ type: 'providers' })}
          className="flex w-full items-center gap-4 py-4 text-left hover:opacity-90"
        >
          <Layers className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">Provider integrations</div>
            <div className="text-xs text-[#9AA4B2]">
              Playable embeds, API references and live TV sources
            </div>
          </div>
          <ChevronRight className="h-4 w-4 text-[#9AA4B2]" />
        </button>

        <button
          type="button"
          onClick={() => pushOverlay({ type: 'downloads' })}
          className="flex w-full items-center gap-4 py-4 text-left hover:opacity-90"
        >
          <DownloadCloud className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">
              Downloads &amp; offline storage
            </div>
            <div className="text-xs text-[#9AA4B2]">Queue, offline library, and concurrency</div>
          </div>
          <ChevronRight className="h-4 w-4 text-[#9AA4B2]" />
        </button>

        <button
          type="button"
          onClick={() => setShowFeedback(true)}
          className="flex w-full items-center gap-4 py-4 text-left hover:opacity-90"
        >
          <MessageSquarePlus className="h-5 w-5 shrink-0 text-[#FFB547]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">Send Feedback</div>
            <div className="text-xs text-[#9AA4B2]">Report a bug, share an idea, or say hello</div>
          </div>
          <ChevronRight className="h-4 w-4 text-[#9AA4B2]" />
        </button>

        {/* About Section (Official Aethryon Labs Branding) */}
        <section className="py-6" aria-labelledby="about-section-title">
          <h2
            id="about-section-title"
            className="mb-3 text-xs font-bold uppercase tracking-wider text-[#9AA4B2]"
          >
            About
          </h2>
          <div className="rounded-2xl border border-[#2A3342] bg-[#141821] p-5">
            <div className="flex flex-col items-start gap-5 sm:flex-row sm:items-center">
              <div className="flex shrink-0 items-center justify-center rounded-xl bg-white px-4 py-2.5 shadow-sm">
                <img
                  src={AETHRYON_BRAND.logoUrl}
                  alt={`${AETHRYON_BRAND.companyName} logo`}
                  className="h-14 w-auto object-contain"
                />
              </div>

              <div className="min-w-0 flex-1 space-y-2.5">
                <div className="flex flex-wrap gap-x-8 gap-y-2">
                  <div>
                    <div className="text-[10px] font-bold uppercase tracking-[0.14em] text-[#9AA4B2]">
                      DEVELOPED BY
                    </div>
                    <div className="text-sm font-bold text-[#F4F5F7]">
                      {AETHRYON_BRAND.companyName}
                    </div>
                  </div>
                  <div>
                    <div className="text-[10px] font-bold uppercase tracking-[0.14em] text-[#9AA4B2]">
                      DEVELOPER
                    </div>
                    <div className="space-y-0.5">
                      {AETHRYON_BRAND.developers.map((dev) => (
                        <div key={dev.name} className="text-sm font-semibold text-[#F4F5F7]">
                          {dev.name}
                        </div>
                      ))}
                    </div>
                  </div>
                </div>

                <div className="text-xs text-[#9AA4B2] tabular-nums">
                  Application Version:{' '}
                  <span className="font-semibold text-[#F4F5F7]">{appVersion}</span>
                </div>
              </div>
            </div>

            <div className="mt-5 flex flex-wrap gap-2 border-t border-[#2A3342]/70 pt-4">
              <button
                type="button"
                onClick={() => openAusLink('get_in_touch_url')}
                className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#090B10] px-4 py-2 text-xs font-bold text-[#F4F5F7] hover:border-[#9AA4B2] hover:bg-[#1C2330]"
              >
                <ExternalLink className="h-3.5 w-3.5" />
                Get In Touch
              </button>
              <button
                type="button"
                onClick={() => openAusLink('support_url')}
                className="inline-flex items-center gap-1.5 rounded-xl border border-[#FFB547]/50 bg-[#FFB547]/15 px-4 py-2 text-xs font-bold text-[#FFB547] hover:bg-[#FFB547]/25"
              >
                <LifeBuoy className="h-3.5 w-3.5" />
                Support
              </button>
            </div>
          </div>
        </section>

        <div className="py-4">
          <div className="flex items-center gap-4">
            <Bug className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
            <div className="min-w-0 flex-1">
              <div className="text-sm font-semibold text-[#F4F5F7]">Error log</div>
              <div className="text-xs text-[#9AA4B2] tabular-nums">
                {logs.length} {logs.length === 1 ? 'entry' : 'entries'}
              </div>
            </div>
            <div className="flex items-center gap-2">
              <button
                type="button"
                disabled={logs.length === 0}
                onClick={() => void copyLog()}
                className="rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330] disabled:opacity-40"
              >
                Copy
              </button>
              <button
                type="button"
                disabled={logs.length === 0}
                onClick={() => {
                  clearLogs();
                  showToast('Error log cleared.');
                }}
                className="rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330] disabled:opacity-40"
              >
                Clear
              </button>
            </div>
          </div>
          {logs.length > 0 && (
            <div className="mt-3 max-h-48 overflow-y-auto rounded-xl border border-[#2A3342] bg-[#141821] p-3 font-mono text-[11px] text-[#9AA4B2]">
              {logs.map((line, i) => (
                <div key={i}>{line}</div>
              ))}
            </div>
          )}
        </div>
      </div>

      {showFeedback && (
        <FeedbackModal appVersion={appVersion} onClose={() => setShowFeedback(false)} />
      )}
    </div>
  );
}
