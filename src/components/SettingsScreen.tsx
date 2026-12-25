import React, { useState } from 'react';
import {
  ArrowLeft,
  Bug,
  ChevronRight,
  DownloadCloud,
  HardDrive,
  Info,
  KeyRound,
  Layers,
  LifeBuoy,
  MessageSquarePlus,
  Server,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { getCurrentAusLinks, openSafeExternalUrl } from '../services/ausLinks';
import { AboutModal } from './modals/AboutModal';
import { FeedbackModal } from './modals/FeedbackModal';

export function SettingsScreen({ onBack }: { onBack: () => void }) {
  const {
    appVersion,
    tmdbConfigured,
    backendAvailable,
    serverUrl,
    updateServerUrl,
    clearBdixCaches,
    logs,
    clearLogs,
    pushOverlay,
    showToast,
  } = useApp();
  const [showFeedback, setShowFeedback] = useState(false);
  const [showAbout, setShowAbout] = useState(false);
  const [serverDraft, setServerDraft] = useState(serverUrl);
  const [savingServer, setSavingServer] = useState(false);

  const openAusLink = (which: 'get_in_touch_url' | 'support_url') => {
    const links = getCurrentAusLinks();
    const ok = openSafeExternalUrl(links[which]);
    if (!ok) {
      showToast('Could not open external link.');
    }
  };

  const handleSaveServerUrl = async () => {
    const trimmed = serverDraft.trim();
    if (trimmed && !/^https?:\/\//i.test(trimmed)) {
      showToast('Server URL must start with http:// or https://');
      return;
    }
    setSavingServer(true);
    try {
      await updateServerUrl(trimmed);
    } finally {
      setSavingServer(false);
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
      <header className="sticky top-0 z-20 flex items-center justify-between gap-3 border-b border-[#2A3342]/70 bg-[#090B10]/95 px-4 pb-3.5 pt-[calc(0.875rem+env(safe-area-inset-top))] backdrop-blur-md sm:px-6">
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

        <div className="py-4">
          <div className="flex items-start gap-4">
            <Server className="mt-0.5 h-5 w-5 shrink-0 text-[#9AA4B2]" />
            <div className="min-w-0 flex-1">
              <div className="text-sm font-semibold text-[#F4F5F7]">
                Backend server URL (optional)
              </div>
              <div className="text-xs text-[#9AA4B2]">
                {backendAvailable
                  ? 'Connected — TMDB, BDIX proxy, site extraction & torrent streaming enabled.'
                  : 'Standalone mode — Anime, TV series & Live TV work directly. Add a hosted AniSere server URL to enable Movies, BDIX proxy & extraction.'}
              </div>
              <div className="mt-2.5 flex flex-wrap gap-2">
                <input
                  type="url"
                  value={serverDraft}
                  onChange={(e) => setServerDraft(e.target.value)}
                  placeholder="https://your-anisere-server.example.com"
                  className="min-w-[200px] flex-1 rounded-lg border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs text-[#F4F5F7] placeholder:text-[#9AA4B2]/70 focus:border-[#E5484D] focus:outline-none"
                />
                <button
                  type="button"
                  disabled={savingServer}
                  onClick={() => void handleSaveServerUrl()}
                  className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#2A3342] disabled:opacity-50"
                >
                  {savingServer ? 'Checking…' : 'Save'}
                </button>
              </div>
            </div>
          </div>
        </div>

        <div className="flex items-center gap-4 py-4">
          <KeyRound className="h-5 w-5 shrink-0 text-[#9AA4B2]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">TMDB API key</div>
            <div className="text-xs text-[#9AA4B2]">
              {tmdbConfigured
                ? 'Configured via server environment variable (TMDB_API_KEY)'
                : backendAvailable
                  ? 'Not set on server — set TMDB_API_KEY in .env to enable movies and regional dramas'
                  : 'Requires a connected AniSere server with TMDB_API_KEY configured'}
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

        <button
          type="button"
          onClick={() => setShowAbout(true)}
          className="flex w-full items-center gap-4 py-4 text-left hover:opacity-90"
        >
          <Info className="h-5 w-5 shrink-0 text-[#E5484D]" />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-[#F4F5F7]">About</div>
            <div className="text-xs text-[#9AA4B2]">Aethryon Labs · Version {appVersion}</div>
          </div>
          <ChevronRight className="h-4 w-4 text-[#9AA4B2]" />
        </button>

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
      {showAbout && (
        <AboutModal
          appVersion={appVersion}
          onClose={() => setShowAbout(false)}
          onToast={showToast}
        />
      )}
    </div>
  );
}
