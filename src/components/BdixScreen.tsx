import React, { useState } from 'react';
import {
  FileJson,
  FolderOpen,
  HardDrive,
  Plus,
  RefreshCw,
  Search,
  Server,
  Trash2,
  Radar,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import type { BdixServer } from '../types/models';
import { BdixBrowserModal } from './modals/BdixBrowserModal';
import {
  AddServerModal,
  CatalogScanModal,
  ImportListModal,
  InspectServerModal,
  ScanRangeModal,
} from './modals/BdixModals';

type ModalKind = null | 'add' | 'catalog' | 'scan' | 'import' | 'inspect';

export function BdixScreen() {
  const {
    bdixServers,
    bdixHealth,
    bdixChecking,
    bdixLastChecked,
    refreshBdixHealth,
    toggleBdixServer,
    removeBdixServer,
  } = useApp();

  const [modal, setModal] = useState<ModalKind>(null);
  const [inspectUrl, setInspectUrl] = useState('');
  const [browseServer, setBrowseServer] = useState<BdixServer | null>(null);

  const enabledCount = bdixServers.filter((s) => s.enabled).length;
  const reachableList = Object.values(bdixHealth).filter((r) => r.reachable);
  const fastestMs =
    reachableList.length > 0
      ? Math.min(...reachableList.map((r) => r.latencyMs ?? 9999))
      : null;

  const summary = bdixChecking
    ? 'Checking servers...'
    : bdixLastChecked == null
      ? 'Not checked yet.'
      : `${reachableList.length} of ${enabledCount} enabled servers reachable${fastestMs != null ? `, fastest ${fastestMs} ms` : ''}`;

  const openInspect = (url = '') => {
    setInspectUrl(url);
    setModal('inspect');
  };

  const statusMeta = (server: BdixServer) => {
    if (!server.enabled) return { text: 'Disabled', color: 'bg-zinc-500' };
    const probe = bdixHealth[server.baseUrl];
    if (!probe) return { text: 'Not checked', color: 'bg-zinc-500' };
    if (probe.reachable) {
      const ms = probe.latencyMs ?? 0;
      return {
        text: `${ms} ms · Score ${probe.score}/100`,
        color: ms < 80 ? 'bg-emerald-400' : ms < 250 ? 'bg-amber-400' : 'bg-orange-400',
      };
    }
    return { text: probe.error ?? 'Unreachable', color: 'bg-[#E5484D]' };
  };

  return (
    <div className="min-h-full pb-12">
      <header className="flex flex-wrap items-center justify-between gap-3 border-b border-[#2A3342]/70 px-4 py-4 sm:px-6">
        <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">BDIX servers</h1>
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => void refreshBdixHealth()}
            disabled={bdixChecking}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330] disabled:opacity-50"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${bdixChecking ? 'animate-spin' : ''}`} />
            Check
          </button>
          <button
            type="button"
            onClick={() => setModal('catalog')}
            className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-3 py-1.5 text-xs font-bold text-white hover:bg-[#d63e43]"
          >
            <Search className="h-3.5 w-3.5" />
            Catalog
          </button>
          <button
            type="button"
            onClick={() => setModal('add')}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <Plus className="h-3.5 w-3.5" />
            Add
          </button>
          <button
            type="button"
            onClick={() => setModal('scan')}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <Radar className="h-3.5 w-3.5" />
            Scan range
          </button>
          <button
            type="button"
            onClick={() => setModal('import')}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <FileJson className="h-3.5 w-3.5" />
            Import
          </button>
          <button
            type="button"
            onClick={() => openInspect()}
            className="inline-flex items-center gap-1.5 rounded-xl border border-[#2A3342] bg-[#141821] px-3 py-1.5 text-xs font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
          >
            <Server className="h-3.5 w-3.5" />
            Inspect
          </button>
        </div>
      </header>

      {bdixServers.length === 0 ? (
        <div className="mx-auto flex max-w-lg flex-col items-center justify-center px-6 py-20 text-center">
          <HardDrive className="h-12 w-12 text-[#9AA4B2]" />
          <h2 className="mt-4 text-base font-bold text-[#F4F5F7]">No BDIX servers yet.</h2>
          <p className="mt-2 text-sm leading-relaxed text-[#9AA4B2]">
            Find servers from the built-in catalog, add one manually, scan an address range, or
            import a JSON list. Without a reachable BDIX server the app plays from online sources.
          </p>
          <div className="mt-5 flex flex-wrap justify-center gap-2">
            <button
              type="button"
              onClick={() => setModal('catalog')}
              className="rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white"
            >
              Find servers (known list)
            </button>
            <button
              type="button"
              onClick={() => setModal('add')}
              className="rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2 text-xs font-semibold text-[#F4F5F7]"
            >
              Add server
            </button>
            <button
              type="button"
              onClick={() => setModal('scan')}
              className="rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2 text-xs font-semibold text-[#F4F5F7]"
            >
              Scan address range
            </button>
            <button
              type="button"
              onClick={() => setModal('import')}
              className="rounded-xl border border-[#2A3342] bg-[#141821] px-4 py-2 text-xs font-semibold text-[#F4F5F7]"
            >
              Import list
            </button>
          </div>
        </div>
      ) : (
        <div className="mx-auto max-w-5xl px-4 py-4 sm:px-6">
          <div className="mb-3 text-xs text-[#9AA4B2] tabular-nums">{summary}</div>
          <div className="divide-y divide-[#2A3342]/70 overflow-hidden rounded-2xl border border-[#2A3342] bg-[#141821]">
            {bdixServers.map((server) => {
              const st = statusMeta(server);
              return (
                <div
                  key={server.baseUrl}
                  className="flex flex-wrap items-center justify-between gap-3 px-4 py-3"
                >
                  <div className="flex min-w-0 flex-1 items-center gap-3">
                    <span className={`h-2.5 w-2.5 shrink-0 rounded-full ${st.color}`} />
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-sm font-bold text-[#F4F5F7]">{server.name}</div>
                      <div className="truncate text-xs text-[#9AA4B2] tabular-nums">
                        {server.kind === 'mediaServer' ? 'Jellyfin/Emby · ' : ''}
                        {server.baseUrl} · {st.text}
                      </div>
                    </div>
                  </div>
                  <div className="flex shrink-0 items-center gap-2">
                    <button
                      type="button"
                      onClick={() => toggleBdixServer(server.baseUrl, !server.enabled)}
                      className={`rounded-lg border px-2.5 py-1 text-[11px] font-semibold transition-colors ${
                        server.enabled
                          ? 'border-emerald-500/40 bg-emerald-500/15 text-emerald-300'
                          : 'border-[#2A3342] bg-[#1C2330] text-[#9AA4B2]'
                      }`}
                    >
                      {server.enabled ? 'Enabled' : 'Disabled'}
                    </button>
                    <button
                      type="button"
                      onClick={() => setBrowseServer(server)}
                      className="inline-flex items-center gap-1 rounded-lg border border-[#2A3342] bg-[#1C2330] px-2.5 py-1 text-[11px] font-semibold text-[#F4F5F7] hover:border-[#E5484D]"
                    >
                      <FolderOpen className="h-3 w-3 text-[#FFB547]" />
                      Browse
                    </button>
                    <button
                      type="button"
                      onClick={() => openInspect(server.baseUrl)}
                      className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-2.5 py-1 text-[11px] font-semibold text-[#F4F5F7] hover:border-[#9AA4B2]"
                    >
                      Inspect
                    </button>
                    <button
                      type="button"
                      onClick={() => removeBdixServer(server.baseUrl)}
                      aria-label={`Delete ${server.name}`}
                      className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#E5484D]"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {modal === 'add' && <AddServerModal onClose={() => setModal(null)} />}
      {modal === 'catalog' && <CatalogScanModal onClose={() => setModal(null)} />}
      {modal === 'scan' && <ScanRangeModal onClose={() => setModal(null)} />}
      {modal === 'import' && <ImportListModal onClose={() => setModal(null)} />}
      {modal === 'inspect' && (
        <InspectServerModal initialUrl={inspectUrl} onClose={() => setModal(null)} />
      )}
      {browseServer && (
        <BdixBrowserModal server={browseServer} onClose={() => setBrowseServer(null)} />
      )}
    </div>
  );
}
