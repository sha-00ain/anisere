import React, { useEffect, useMemo, useState } from 'react';
import {
  Check,
  FileJson,
  HardDrive,
  Loader2,
  Plus,
  Radar,
  Search,
  Server,
  X,
} from 'lucide-react';
import { useApp } from '../../context/AppContext';
import { apiUrl, isBackendAvailable, parseJsonSafely } from '../../services/apiBase';
import { nativeBdixInspect, nativeBdixProbe } from '../../services/nativeEngines';
import type { BdixCatalogEntry, BdixProbeResult, BdixServer } from '../../types/models';
import { expandCidr, normalizeBaseUrl } from '../../utils/format';

function ModalFrame({
  title,
  subtitle,
  icon,
  onClose,
  wide = false,
  children,
}: {
  title: string;
  subtitle?: string;
  icon: React.ReactNode;
  onClose: () => void;
  wide?: boolean;
  children: React.ReactNode;
}) {
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-xs"
      onClick={onClose}
    >
      <div
        className={`flex max-h-[88vh] w-full flex-col rounded-2xl border border-[#2A3342] bg-[#141821] shadow-2xl ${
          wide ? 'max-w-2xl' : 'max-w-lg'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-[#2A3342]/70 px-6 py-4">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#E5484D]/15 text-[#E5484D]">
              {icon}
            </div>
            <div>
              <h2 className="text-base font-bold text-[#F4F5F7]">{title}</h2>
              {subtitle && <p className="text-xs text-[#9AA4B2]">{subtitle}</p>}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            <X className="h-5 w-5" />
          </button>
        </div>
        <div className="overflow-y-auto px-6 py-5">{children}</div>
      </div>
    </div>
  );
}

export function AddServerModal({ onClose }: { onClose: () => void }) {
  const { addBdixServer } = useApp();
  const [name, setName] = useState('');
  const [rawUrl, setRawUrl] = useState('');
  const [kind, setKind] = useState<'listing' | 'mediaServer'>('listing');
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const baseUrl = normalizeBaseUrl(rawUrl);
    if (!baseUrl) {
      setError('Enter a valid http:// or https:// server address.');
      return;
    }
    const displayName = name.trim() || new URL(baseUrl).hostname;
    addBdixServer({
      name: displayName,
      baseUrl,
      paths: ['/'],
      enabled: true,
      origin: 'user',
      kind,
      username: username.trim() || undefined,
      password: password || undefined,
    });
    onClose();
  };

  return (
    <ModalFrame
      title="Add BDIX server"
      subtitle="HTTP directory listing or Jellyfin/Emby media server"
      icon={<Plus className="h-5 w-5" />}
      onClose={onClose}
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        <div>
          <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">Name</label>
          <input
            type="text"
            value={name}
            onChange={(e) => setName(e.target.value)}
            placeholder="CircleFTP"
            className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
          />
        </div>

        <div>
          <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
            Server URL
          </label>
          <input
            type="text"
            value={rawUrl}
            onChange={(e) => {
              setRawUrl(e.target.value);
              if (error) setError(null);
            }}
            placeholder="http://172.16.50.4/"
            autoFocus
            className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 font-mono text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
          />
        </div>

        <div>
          <span className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">Server type</span>
          <div className="grid grid-cols-2 gap-2">
            {(
              [
                ['listing', 'HTTP Directory'],
                ['mediaServer', 'Jellyfin / Emby'],
              ] as const
            ).map(([value, label]) => (
              <button
                key={value}
                type="button"
                onClick={() => setKind(value)}
                className={`rounded-xl border px-3 py-2 text-xs font-semibold transition-colors ${
                  kind === value
                    ? 'border-[#E5484D] bg-[#E5484D]/15 text-[#F4F5F7]'
                    : 'border-[#2A3342] bg-[#090B10] text-[#9AA4B2] hover:text-[#F4F5F7]'
                }`}
              >
                {label}
              </button>
            ))}
          </div>
        </div>

        {kind === 'mediaServer' && (
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
                Username (optional)
              </label>
              <input
                type="text"
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2 text-sm text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
              />
            </div>
            <div>
              <label className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">
                Password (optional)
              </label>
              <input
                type="password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3 py-2 text-sm text-[#F4F5F7] focus:border-[#E5484D] focus:outline-none"
              />
            </div>
          </div>
        )}

        {error && <p className="text-xs font-medium text-[#E5484D]">{error}</p>}

        <div className="flex items-center justify-end gap-2 pt-2">
          <button
            type="button"
            onClick={onClose}
            className="rounded-xl border border-[#2A3342] px-4 py-2 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            Cancel
          </button>
          <button
            type="submit"
            className="rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
          >
            Add server
          </button>
        </div>
      </form>
    </ModalFrame>
  );
}

export function CatalogScanModal({ onClose }: { onClose: () => void }) {
  const { bdixServers, addBdixServer, addBdixServersBulk, showToast } = useApp();
  const [entries, setEntries] = useState<BdixCatalogEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [query, setQuery] = useState('');
  const [probing, setProbing] = useState<Record<string, boolean>>({});
  const [probeMap, setProbeMap] = useState<Record<string, BdixProbeResult>>({});
  const [selected, setSelected] = useState<Record<string, BdixServer>>({});

  useEffect(() => {
    let active = true;
    fetch('/assets/bdix_catalog.json')
      .then((res) => res.json())
      .then((data: { entries?: BdixCatalogEntry[] } | BdixCatalogEntry[]) => {
        if (!active) return;
        const list = Array.isArray(data) ? data : Array.isArray(data.entries) ? data.entries : [];
        setEntries(list);
      })
      .catch(() => {
        if (active) setEntries([]);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const existingSet = useMemo(
    () => new Set(bdixServers.map((s) => s.baseUrl)),
    [bdixServers]
  );

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return entries;
    return entries.filter(
      (entry) =>
        entry.name.toLowerCase().includes(q) ||
        entry.links.some((link) => link.toLowerCase().includes(q))
    );
  }, [entries, query]);

  const probeLink = async (rawLink: string) => {
    const norm = normalizeBaseUrl(rawLink);
    if (!norm) return;
    setProbing((prev) => ({ ...prev, [norm]: true }));
    try {
      if (!isBackendAvailable()) {
        const res = await nativeBdixProbe(norm);
        setProbeMap((prev) => ({ ...prev, [norm]: res }));
        return;
      }
      const res = await fetch(apiUrl('/api/bdix/probe'), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: norm }),
      });
      const parsed = await parseJsonSafely<BdixProbeResult>(res);
      if (!parsed.ok) throw new Error('Probe failed');
      setProbeMap((prev) => ({ ...prev, [norm]: parsed.data }));
    } catch {
      setProbeMap((prev) => ({
        ...prev,
        [norm]: { reachable: false, score: 0, error: 'Failed', kind: 'listing' },
      }));
    } finally {
      setProbing((prev) => ({ ...prev, [norm]: false }));
    }
  };

  const toggleSelected = (name: string, rawLink: string) => {
    const norm = normalizeBaseUrl(rawLink);
    if (!norm) return;
    setSelected((prev) => {
      const next = { ...prev };
      if (next[norm]) {
        delete next[norm];
      } else {
        const result = probeMap[norm];
        next[norm] = {
          name,
          baseUrl: norm,
          paths: ['/'],
          enabled: true,
          origin: 'scan',
          kind: result?.kind ?? 'listing',
        };
      }
      return next;
    });
  };

  const addSelected = () => {
    const list = Object.values(selected);
    if (list.length === 0) return;
    const count = addBdixServersBulk(list);
    showToast(`Added ${count} server${count === 1 ? '' : 's'} from catalog.`);
    setSelected({});
    onClose();
  };

  const selectedCount = Object.keys(selected).length;

  return (
    <ModalFrame
      title="BDIX catalog"
      subtitle="Browse bundled ISP media servers and add the ones reachable on your network"
      icon={<HardDrive className="h-5 w-5" />}
      onClose={onClose}
      wide
    >
      <div className="space-y-4">
        <div className="relative">
          <Search className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[#9AA4B2]" />
          <input
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Filter by server name or URL..."
            className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] py-2.5 pr-4 pl-10 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
          />
        </div>

        {selectedCount > 0 && (
          <div className="flex items-center justify-between rounded-xl border border-[#E5484D]/40 bg-[#E5484D]/10 px-4 py-2.5">
            <span className="text-xs font-semibold text-[#F4F5F7]">
              {selectedCount} selected
            </span>
            <button
              type="button"
              onClick={addSelected}
              className="rounded-lg bg-[#E5484D] px-3 py-1.5 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              Add selected
            </button>
          </div>
        )}

        {loading ? (
          <div className="flex items-center justify-center py-12 text-[#9AA4B2]">
            <Loader2 className="mr-2 h-4 w-4 animate-spin" />
            <span className="text-xs">Loading catalog...</span>
          </div>
        ) : filtered.length === 0 ? (
          <p className="py-10 text-center text-xs text-[#9AA4B2]">No catalog entries match.</p>
        ) : (
          <div className="space-y-2.5">
            {filtered.map((entry) => (
              <div
                key={`${entry.number}_${entry.name}`}
                className="rounded-xl border border-[#2A3342] bg-[#090B10] p-3.5"
              >
                <div className="flex items-center justify-between gap-2">
                  <h3 className="text-sm font-bold text-[#F4F5F7]">{entry.name}</h3>
                  <span className="text-[11px] text-[#9AA4B2] tabular-nums">
                    {entry.links.length} link{entry.links.length === 1 ? '' : 's'}
                  </span>
                </div>
                <div className="mt-2 space-y-1.5">
                  {entry.links.map((link) => {
                    const norm = normalizeBaseUrl(link);
                    if (!norm) return null;
                    const alreadyAdded = existingSet.has(norm);
                    const isSelected = Boolean(selected[norm]);
                    const probe = probeMap[norm];
                    const busy = Boolean(probing[norm]);
                    return (
                      <div
                        key={norm}
                        className="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-[#2A3342]/60 bg-[#141821] px-3 py-2"
                      >
                        <div className="min-w-0 flex-1">
                          <p className="truncate font-mono text-[11px] text-[#F4F5F7]">{norm}</p>
                          {probe && (
                            <p
                              className={`mt-0.5 text-[11px] ${
                                probe.reachable ? 'text-emerald-400' : 'text-[#9AA4B2]'
                              }`}
                            >
                              {probe.reachable
                                ? `Reachable · ${probe.latencyMs ?? 0}ms · ${probe.serverHint || probe.kind}`
                                : probe.error || 'Unreachable'}
                            </p>
                          )}
                        </div>
                        <div className="flex items-center gap-1.5">
                          <button
                            type="button"
                            onClick={() => void probeLink(norm)}
                            disabled={busy}
                            className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-2.5 py-1 text-[11px] font-semibold text-[#F4F5F7] hover:border-[#9AA4B2] disabled:opacity-50"
                          >
                            {busy ? 'Probing...' : 'Probe'}
                          </button>
                          {alreadyAdded ? (
                            <span className="inline-flex items-center gap-1 rounded-lg bg-emerald-500/15 px-2.5 py-1 text-[11px] font-semibold text-emerald-300">
                              <Check className="h-3 w-3" />
                              Added
                            </span>
                          ) : (
                            <>
                              <button
                                type="button"
                                onClick={() => toggleSelected(entry.name, norm)}
                                className={`rounded-lg border px-2.5 py-1 text-[11px] font-semibold ${
                                  isSelected
                                    ? 'border-[#E5484D] bg-[#E5484D]/15 text-[#F4F5F7]'
                                    : 'border-[#2A3342] text-[#9AA4B2] hover:text-[#F4F5F7]'
                                }`}
                              >
                                {isSelected ? 'Selected' : 'Select'}
                              </button>
                              <button
                                type="button"
                                onClick={() =>
                                  addBdixServer({
                                    name: entry.name,
                                    baseUrl: norm,
                                    paths: ['/'],
                                    enabled: true,
                                    origin: 'scan',
                                    kind: probe?.kind ?? 'listing',
                                  })
                                }
                                className="rounded-lg bg-[#E5484D] px-2.5 py-1 text-[11px] font-bold text-white hover:bg-[#d63e43]"
                              >
                                Add
                              </button>
                            </>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </ModalFrame>
  );
}

interface ScanHit {
  url: string;
  result: BdixProbeResult;
}

export function ScanRangeModal({ onClose }: { onClose: () => void }) {
  const { addBdixServer, bdixServers } = useApp();
  const [cidr, setCidr] = useState('172.16.50.0/28');
  const [scanning, setScanning] = useState(false);
  const [checked, setChecked] = useState(0);
  const [total, setTotal] = useState(0);
  const [hits, setHits] = useState<ScanHit[]>([]);
  const [error, setError] = useState<string | null>(null);

  const existingSet = useMemo(
    () => new Set(bdixServers.map((s) => s.baseUrl)),
    [bdixServers]
  );

  const handleScan = async (e: React.FormEvent) => {
    e.preventDefault();
    const targets = expandCidr(cidr, 32);
    if (targets.length === 0) {
      setError('Enter a valid IPv4 address or CIDR range (e.g. 172.16.50.0/28).');
      return;
    }
    setError(null);
    setHits([]);
    setChecked(0);
    setTotal(targets.length);
    setScanning(true);

    try {
      const batchSize = 6;
      for (let i = 0; i < targets.length; i += batchSize) {
        const batch = targets.slice(i, i + batchSize);
        const results = await Promise.all(
          batch.map(async (url) => {
            try {
              if (!isBackendAvailable()) {
                const probe = await nativeBdixProbe(url);
                return { url, result: probe };
              }
              const res = await fetch(apiUrl('/api/bdix/probe'), {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ url }),
              });
              const parsed = await parseJsonSafely<BdixProbeResult>(res);
              if (!parsed.ok) throw new Error('Probe failed');
              return { url, result: parsed.data };
            } catch {
              return {
                url,
                result: { reachable: false, score: 0, kind: 'listing' as const },
              };
            }
          })
        );
        const reachable = results.filter((r) => r.result.reachable);
        if (reachable.length > 0) {
          setHits((prev) => [...prev, ...reachable]);
        }
        setChecked((prev) => prev + batch.length);
      }
    } finally {
      setScanning(false);
    }
  };

  return (
    <ModalFrame
      title="Scan IP range"
      subtitle="Probe up to 32 hosts in a CIDR block for active HTTP/media servers"
      icon={<Radar className="h-5 w-5" />}
      onClose={onClose}
    >
      <form onSubmit={handleScan} className="space-y-4">
        <div className="flex gap-2">
          <input
            type="text"
            value={cidr}
            onChange={(e) => {
              setCidr(e.target.value);
              if (error) setError(null);
            }}
            placeholder="172.16.50.0/28"
            className="flex-1 rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 font-mono text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
          />
          <button
            type="submit"
            disabled={scanning}
            className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43] disabled:opacity-60"
          >
            {scanning && <Loader2 className="h-3.5 w-3.5 animate-spin" />}
            {scanning ? 'Scanning' : 'Scan'}
          </button>
        </div>

        {error && <p className="text-xs font-medium text-[#E5484D]">{error}</p>}

        {total > 0 && (
          <div>
            <div className="flex items-center justify-between text-xs text-[#9AA4B2]">
              <span>
                Checked {checked} of {total} hosts
              </span>
              <span className="tabular-nums">{hits.length} reachable</span>
            </div>
            <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-[#090B10]">
              <div
                className="h-full rounded-full bg-[#E5484D] transition-all"
                style={{ width: `${Math.min(100, Math.round((checked / total) * 100))}%` }}
              />
            </div>
          </div>
        )}

        {hits.length > 0 && (
          <div className="space-y-2">
            {hits.map(({ url, result }) => {
              const added = existingSet.has(url);
              const host = new URL(url).hostname;
              return (
                <div
                  key={url}
                  className="flex items-center justify-between gap-3 rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5"
                >
                  <div className="min-w-0">
                    <p className="truncate font-mono text-xs font-semibold text-[#F4F5F7]">
                      {url}
                    </p>
                    <p className="mt-0.5 text-[11px] text-emerald-400">
                      {result.latencyMs ?? 0}ms · {result.serverHint || result.kind}
                    </p>
                  </div>
                  {added ? (
                    <span className="inline-flex items-center gap-1 rounded-lg bg-emerald-500/15 px-2.5 py-1 text-[11px] font-semibold text-emerald-300">
                      <Check className="h-3 w-3" />
                      Added
                    </span>
                  ) : (
                    <button
                      type="button"
                      onClick={() =>
                        addBdixServer({
                          name: host,
                          baseUrl: url,
                          paths: ['/'],
                          enabled: true,
                          origin: 'scan',
                          kind: result.kind,
                        })
                      }
                      className="rounded-lg bg-[#E5484D] px-3 py-1 text-[11px] font-bold text-white hover:bg-[#d63e43]"
                    >
                      Add
                    </button>
                  )}
                </div>
              );
            })}
          </div>
        )}

        {!scanning && total > 0 && hits.length === 0 && (
          <p className="py-4 text-center text-xs text-[#9AA4B2]">
            No reachable servers found in this range.
          </p>
        )}
      </form>
    </ModalFrame>
  );
}

export function ImportListModal({ onClose }: { onClose: () => void }) {
  const { addBdixServersBulk, showToast } = useApp();
  const [text, setText] = useState('');
  const [error, setError] = useState<string | null>(null);

  const handleImport = (e: React.FormEvent) => {
    e.preventDefault();
    const raw = text.trim();
    if (!raw) {
      setError('Paste a JSON array or {"servers":[...]} payload.');
      return;
    }
    let parsed: unknown;
    try {
      parsed = JSON.parse(raw);
    } catch {
      setError('Invalid JSON syntax.');
      return;
    }
    const items = Array.isArray(parsed)
      ? parsed
      : parsed && typeof parsed === 'object' && Array.isArray((parsed as { servers?: unknown }).servers)
        ? (parsed as { servers: unknown[] }).servers
        : null;
    if (!items) {
      setError('Expected a JSON array or an object with a "servers" array.');
      return;
    }

    const valid: BdixServer[] = [];
    for (const item of items) {
      if (!item || typeof item !== 'object') continue;
      const obj = item as Record<string, unknown>;
      const rawUrl = typeof obj.baseUrl === 'string' ? obj.baseUrl : typeof obj.url === 'string' ? obj.url : '';
      const baseUrl = normalizeBaseUrl(rawUrl);
      if (!baseUrl) continue;
      const name =
        typeof obj.name === 'string' && obj.name.trim()
          ? obj.name.trim()
          : new URL(baseUrl).hostname;
      const kind = obj.kind === 'mediaServer' ? 'mediaServer' : 'listing';
      valid.push({
        name,
        baseUrl,
        paths: Array.isArray(obj.paths)
          ? obj.paths.filter((p): p is string => typeof p === 'string' && p.length > 0)
          : ['/'],
        enabled: obj.enabled !== false,
        origin: 'imported',
        kind,
        username: typeof obj.username === 'string' ? obj.username : undefined,
        password: typeof obj.password === 'string' ? obj.password : undefined,
      });
    }

    if (valid.length === 0) {
      setError('No valid http:// or https:// server entries found.');
      return;
    }

    const added = addBdixServersBulk(valid);
    showToast(`Imported ${added} new server${added === 1 ? '' : 's'}.`);
    onClose();
  };

  return (
    <ModalFrame
      title="Import server list"
      subtitle='Paste JSON containing an array or {"servers": [...]}'
      icon={<FileJson className="h-5 w-5" />}
      onClose={onClose}
    >
      <form onSubmit={handleImport} className="space-y-4">
        <textarea
          rows={9}
          value={text}
          onChange={(e) => {
            setText(e.target.value);
            if (error) setError(null);
          }}
          placeholder={`{\n  "servers": [\n    { "name": "CircleFTP", "baseUrl": "http://172.16.50.4/" }\n  ]\n}`}
          autoFocus
          className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] p-3.5 font-mono text-xs text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
        />

        {error && <p className="text-xs font-medium text-[#E5484D]">{error}</p>}

        <div className="flex items-center justify-end gap-2">
          <button
            type="button"
            onClick={onClose}
            className="rounded-xl border border-[#2A3342] px-4 py-2 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            Cancel
          </button>
          <button
            type="submit"
            className="rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43]"
          >
            Import
          </button>
        </div>
      </form>
    </ModalFrame>
  );
}

interface InspectResult {
  url: string;
  reachable: boolean;
  latencyMs?: number;
  kind: 'listing' | 'mediaServer';
  summary: string;
  statusCode?: number;
  linksFound?: number;
  error?: string;
}

export function InspectServerModal({
  initialUrl = '',
  onClose,
}: {
  initialUrl?: string;
  onClose: () => void;
}) {
  const { addBdixServer, bdixServers } = useApp();
  const [url, setUrl] = useState(initialUrl);
  const [loading, setLoading] = useState(false);
  const [result, setResult] = useState<InspectResult | null>(null);
  const [error, setError] = useState<string | null>(null);

  const runInspect = async (target: string) => {
    const normalized = normalizeBaseUrl(target);
    if (!normalized) {
      setError('Enter a valid http:// or https:// address.');
      return;
    }
    setError(null);
    setLoading(true);
    setResult(null);
    try {
      if (!isBackendAvailable()) {
        const started = Date.now();
        const info = await nativeBdixInspect(normalized);
        const linksFound = info.sampleEntries.length;
        const summary = info.reachable
          ? info.kind === 'mediaServer'
            ? `Detected ${info.title || 'Jellyfin/Emby media server'} directly from this device.`
            : linksFound > 0
              ? `Found ${linksFound} entries${info.title ? ` (${info.title})` : ''}${info.serverHeader ? ` · ${info.serverHeader}` : ''}.`
              : `Server responded${info.title ? ` with "${info.title}"` : ''}.`
          : info.error || 'Server did not respond with a reachable status.';
        setResult({
          url: normalized,
          reachable: info.reachable,
          latencyMs: Date.now() - started,
          kind: info.kind,
          summary,
          statusCode: info.statusCode,
          linksFound,
          error: info.error,
        });
        return;
      }
      const res = await fetch(apiUrl('/api/bdix/inspect'), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: normalized }),
      });
      const parsed = await parseJsonSafely<InspectResult>(res);
      if (!parsed.ok) {
        setError('Inspection failed.');
      } else if (!res.ok) {
        setError(parsed.data.error || 'Inspection failed.');
      } else {
        setResult(parsed.data);
      }
    } catch {
      setError('Could not inspect server.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (initialUrl) {
      void runInspect(initialUrl);
    }
  }, [initialUrl]);

  const alreadyAdded = result
    ? bdixServers.some((s) => s.baseUrl === result.url)
    : false;

  return (
    <ModalFrame
      title="Inspect server"
      subtitle="Check reachability, latency, and detect Jellyfin/Emby or HTTP directories"
      icon={<Server className="h-5 w-5" />}
      onClose={onClose}
    >
      <div className="space-y-4">
        <form
          onSubmit={(e) => {
            e.preventDefault();
            void runInspect(url);
          }}
          className="flex gap-2"
        >
          <input
            type="text"
            value={url}
            onChange={(e) => {
              setUrl(e.target.value);
              if (error) setError(null);
            }}
            placeholder="http://172.16.50.4/"
            className="flex-1 rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 font-mono text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
          />
          <button
            type="submit"
            disabled={loading}
            className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43] disabled:opacity-60"
          >
            {loading && <Loader2 className="h-3.5 w-3.5 animate-spin" />}
            Inspect
          </button>
        </form>

        {error && <p className="text-xs font-medium text-[#E5484D]">{error}</p>}

        {result && (
          <div className="space-y-3 rounded-xl border border-[#2A3342] bg-[#090B10] p-4">
            <div className="flex items-center justify-between gap-2">
              <span
                className={`rounded-lg px-2.5 py-1 text-[11px] font-bold ${
                  result.reachable
                    ? 'bg-emerald-500/15 text-emerald-300'
                    : 'bg-[#E5484D]/15 text-[#E5484D]'
                }`}
              >
                {result.reachable ? 'Reachable' : 'Unreachable'}
              </span>
              <span className="text-xs text-[#9AA4B2] tabular-nums">
                {result.latencyMs ?? 0}ms
                {result.statusCode ? ` · HTTP ${result.statusCode}` : ''}
              </span>
            </div>

            <p className="font-mono text-xs text-[#F4F5F7]">{result.url}</p>
            <p className="text-xs leading-relaxed text-[#9AA4B2]">{result.summary}</p>

            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-[#2A3342]/60 pt-3 text-[11px] text-[#9AA4B2]">
              <span>
                Type:{' '}
                <strong className="text-[#F4F5F7]">
                  {result.kind === 'mediaServer' ? 'Jellyfin / Emby' : 'HTTP Listing'}
                </strong>
                {typeof result.linksFound === 'number' && result.linksFound > 0
                  ? ` · ${result.linksFound} links`
                  : ''}
              </span>

              {result.reachable && !alreadyAdded && (
                <button
                  type="button"
                  onClick={() => {
                    addBdixServer({
                      name: new URL(result.url).hostname,
                      baseUrl: result.url,
                      paths: ['/'],
                      enabled: true,
                      origin: 'user',
                      kind: result.kind,
                    });
                  }}
                  className="rounded-lg bg-[#E5484D] px-3 py-1 text-[11px] font-bold text-white hover:bg-[#d63e43]"
                >
                  Add server
                </button>
              )}
              {alreadyAdded && (
                <span className="inline-flex items-center gap-1 text-emerald-400">
                  <Check className="h-3.5 w-3.5" />
                  In server list
                </span>
              )}
            </div>
          </div>
        )}
      </div>
    </ModalFrame>
  );
}
