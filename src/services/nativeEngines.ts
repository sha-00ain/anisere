import type { MediaType } from '../types/media';
import type {
  BdixDirEntry,
  BdixMatch,
  BdixProbeResult,
  BdixServer,
  BestFreeStreamingDirectory,
  BestFreeStreamingSite,
  ExtractedStream,
  ScrapeResponse,
  TorrentSearchResult,
} from '../types/models';
import { getExtractSitesForType } from './extractSites';

const VIDEO_EXT_RE = /\.(mp4|mkv|webm|mov|m4v|avi|ts|m3u8)(\?|#|$)/i;
const M3U8_RE = /https?:\/\/[^\s"'<>\\]+\.m3u8(?:\?[^\s"'<>\\]*)?/gi;
const MP4_RE = /https?:\/\/[^\s"'<>\\]+\.mp4(?:\?[^\s"'<>\\]*)?/gi;
const EMBED_IFRAME_RE = /<iframe[^>]+src=["'](https?:\/\/[^"']+)["']/gi;

const DEFAULT_TRACKERS = [
  'udp://tracker.opentrackr.org:1337/announce',
  'udp://open.stealth.si:80/announce',
  'udp://tracker.torrent.eu.org:451/announce',
  'udp://tracker.bittor.pw:1337/announce',
  'udp://open.demonii.com:1337/announce',
  'udp://exodus.desync.com:6969/announce',
];

function buildMagnet(infoHash: string, title: string): string {
  const tr = DEFAULT_TRACKERS.map((t) => `&tr=${encodeURIComponent(t)}`).join('');
  return `magnet:?xt=urn:btih:${infoHash.toLowerCase()}&dn=${encodeURIComponent(title)}${tr}`;
}

function normalizeQuery(text: string): string {
  return text
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function titleTokens(title: string): string[] {
  const stop = new Set(['the', 'and', 'for', 'with', 'from', 'season', 'episode', 'part']);
  return normalizeQuery(title)
    .split(' ')
    .filter((w) => w.length >= 2 && !stop.has(w));
}

function scoreName(name: string, queryTitle: string, altTitles: string[], year?: number): number {
  const norm = normalizeQuery(name);
  if (!norm) return 0;
  const targets = [queryTitle, ...altTitles].filter(Boolean);
  let best = 0;

  for (const target of targets) {
    const qNorm = normalizeQuery(target);
    if (!qNorm) continue;
    if (norm.includes(qNorm)) {
      best = Math.max(best, 80);
    } else {
      const tokens = titleTokens(target);
      if (tokens.length === 0) continue;
      const hitCount = tokens.filter((t) => norm.includes(t)).length;
      const ratio = hitCount / tokens.length;
      if (ratio >= 0.65) {
        best = Math.max(best, Math.round(ratio * 70));
      }
    }
  }
  if (best > 0 && year && norm.includes(String(year))) {
    best += 15;
  }
  return best;
}

function decodeHtmlEntity(str: string): string {
  return str
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}

function parseAutoIndexEntries(html: string, baseUrl: string): BdixDirEntry[] {
  const entries: BdixDirEntry[] = [];
  const seen = new Set<string>();
  const linkRe = /<a\s+[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
  let match: RegExpExecArray | null;

  while ((match = linkRe.exec(html)) !== null) {
    const rawHref = decodeHtmlEntity(match[1].trim());
    const rawLabel = decodeHtmlEntity(match[2].replace(/<[^>]*>/g, '').trim());
    if (
      !rawHref ||
      rawHref.startsWith('#') ||
      rawHref.startsWith('javascript:') ||
      rawHref.startsWith('mailto:')
    ) {
      continue;
    }
    if (
      rawHref.startsWith('?') ||
      rawHref === '../' ||
      rawHref === './' ||
      rawLabel.toLowerCase() === 'parent directory'
    ) {
      continue;
    }
    let resolved: string;
    try {
      resolved = new URL(rawHref, baseUrl).toString();
    } catch {
      continue;
    }
    if (!/^https?:\/\//i.test(resolved) || seen.has(resolved)) continue;
    seen.add(resolved);

    const isVideo = VIDEO_EXT_RE.test(resolved);
    const isDir = !isVideo && (rawHref.endsWith('/') || !/\.[a-z0-9]{2,5}(\?|$)/i.test(resolved));
    const displayName =
      rawLabel || decodeURIComponent(rawHref.split('/').filter(Boolean).pop() || rawHref);

    if (isVideo || isDir) {
      entries.push({
        name: displayName,
        url: resolved,
        isDir,
        isVideo,
      });
    }
  }
  return entries;
}

async function fetchWithTimeout(
  url: string,
  timeoutMs = 8000,
  init?: RequestInit
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

export async function nativeBdixProbe(url: string): Promise<BdixProbeResult> {
  const start = Date.now();
  try {
    const res = await fetchWithTimeout(url, 6000);
    const latencyMs = Date.now() - start;
    const text = await res.text();
    const isListing = /index of|parent directory|<a\s+href=/i.test(text);
    const isMedia = /emby|jellyfin|plex/i.test(text);
    return {
      reachable: res.ok || res.status === 401 || res.status === 403,
      latencyMs,
      statusCode: res.status,
      score: res.ok ? (isListing ? 85 : 70) : 20,
      kind: isMedia ? 'mediaServer' : 'listing',
      serverHint: res.headers.get('server') || undefined,
    };
  } catch (err) {
    return {
      reachable: false,
      score: 0,
      error: err instanceof Error ? err.message : 'Unreachable',
      kind: 'listing',
    };
  }
}

export async function nativeBdixBrowse(
  url: string
): Promise<{ url: string; entries: BdixDirEntry[] }> {
  const res = await fetchWithTimeout(url, 9000);
  if (!res.ok) {
    throw new Error(`HTTP ${res.status} while opening directory`);
  }
  const html = await res.text();
  return {
    url,
    entries: parseAutoIndexEntries(html, url.endsWith('/') ? url : `${url}/`),
  };
}

export async function nativeBdixInspect(url: string): Promise<{
  reachable: boolean;
  statusCode?: number;
  kind: 'listing' | 'mediaServer';
  title?: string;
  serverHeader?: string;
  detectedPaths: string[];
  sampleEntries: string[];
  error?: string;
}> {
  const res = await fetchWithTimeout(url, 7000);
  const html = await res.text();
  const title = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i)?.[1]?.trim();
  const entries = parseAutoIndexEntries(html, url.endsWith('/') ? url : `${url}/`);
  const isMedia = /emby|jellyfin|plex/i.test(html);
  return {
    reachable: res.ok,
    statusCode: res.status,
    kind: isMedia ? 'mediaServer' : 'listing',
    title,
    serverHeader: res.headers.get('server') || undefined,
    detectedPaths: entries
      .filter((e) => e.isDir)
      .slice(0, 8)
      .map((e) => e.url),
    sampleEntries: entries.slice(0, 12).map((e) => e.name),
  };
}

export async function nativeBdixSearch(opts: {
  servers: BdixServer[];
  title: string;
  altTitles?: string[];
  year?: number;
  type: MediaType;
  season?: number;
  episode?: number;
}): Promise<{ matches: BdixMatch[]; searchedServers: number }> {
  const matches: BdixMatch[] = [];
  const altTitles = opts.altTitles ?? [];
  const seenUrls = new Set<string>();
  const targets = opts.servers.filter((s) => s.enabled).slice(0, 12);

  await Promise.all(
    targets.map(async (server) => {
      const startPaths = server.paths.length > 0 ? server.paths : ['/'];
      const queue: Array<{ url: string; depth: number; label: string }> = startPaths
        .slice(0, 3)
        .map((p) => {
          try {
            const full = new URL(
              p,
              server.baseUrl.endsWith('/') ? server.baseUrl : `${server.baseUrl}/`
            ).toString();
            return { url: full, depth: 0, label: p };
          } catch {
            return { url: server.baseUrl, depth: 0, label: '/' };
          }
        });

      const visited = new Set<string>();
      let fetched = 0;

      while (queue.length > 0 && fetched < 10) {
        const node = queue.shift()!;
        if (visited.has(node.url)) continue;
        visited.add(node.url);
        fetched += 1;

        try {
          const res = await fetchWithTimeout(node.url, 5500);
          if (!res.ok) continue;
          const html = await res.text();
          const entries = parseAutoIndexEntries(
            html,
            node.url.endsWith('/') ? node.url : `${node.url}/`
          );

          for (const entry of entries) {
            const sc = scoreName(entry.name, opts.title, altTitles, opts.year);
            if (entry.isVideo && sc >= 45 && !seenUrls.has(entry.url)) {
              seenUrls.add(entry.url);
              matches.push({
                serverName: server.name,
                serverUrl: server.baseUrl,
                title: entry.name,
                url: entry.url,
                kind: server.kind,
                pathLabel: node.label,
                score: sc,
              });
            } else if (entry.isDir && node.depth < 2) {
              const folderHint =
                /movie|film|series|tv|anime|bangla|hindi|english|dual|4k|1080|720/i.test(
                  entry.name
                );
              if (sc >= 40 || (node.depth === 0 && folderHint)) {
                queue.push({
                  url: entry.url,
                  depth: node.depth + 1,
                  label: `${node.label}/${entry.name}`.replace(/\/+/g, '/'),
                });
              }
            }
          }
        } catch {
          // continue crawling remaining folders/servers
        }
      }
    })
  );

  matches.sort((a, b) => b.score - a.score);
  return { matches: matches.slice(0, 40), searchedServers: targets.length };
}

// ---------------------------------------------------------------------------
// BestFreeStreaming.org & site extractor (runs natively on Android/TV/Desktop)
// ---------------------------------------------------------------------------
const BFS_CACHE = new Map<string, { at: number; dir: BestFreeStreamingDirectory }>();

function parseBfsSites(html: string): BestFreeStreamingSite[] {
  const sites: BestFreeStreamingSite[] = [];
  const seen = new Set<string>();
  const linkRe = /<a\s+[^>]*href=["'](https?:\/\/[^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
  let m: RegExpExecArray | null;
  while ((m = linkRe.exec(html)) !== null) {
    const rawUrl = decodeHtmlEntity(m[1].trim());
    let parsed: URL;
    try {
      parsed = new URL(rawUrl);
    } catch {
      continue;
    }
    const host = parsed.hostname.replace(/^www\./, '').toLowerCase();
    if (
      !host ||
      host.includes('bestfreestreaming.org') ||
      host.includes('discord.') ||
      host.includes('reddit.com') ||
      host.includes('github.com') ||
      host.includes('twitter.com') ||
      host.includes('x.com') ||
      host.includes('t.me') ||
      host.includes('google.') ||
      seen.has(host)
    ) {
      continue;
    }
    seen.add(host);
    const label = decodeHtmlEntity(m[2].replace(/<[^>]*>/g, '').trim()) || host;
    sites.push({
      id: `bfs-${host.replace(/[^a-z0-9]/g, '-')}`,
      name: label.length > 36 ? host : label,
      url: `${parsed.origin}/`,
      base: parsed.origin,
    });
  }
  return sites.slice(0, 60);
}

export async function nativeBestFreeStreamingDirectory(
  type: MediaType,
  refresh = false
): Promise<BestFreeStreamingDirectory> {
  const category = type === 'anime' ? 'anime' : type === 'series' ? 'tv-shows' : 'movies';
  const cached = BFS_CACHE.get(category);
  if (!refresh && cached && Date.now() - cached.at < 15 * 60 * 1000) {
    return cached.dir;
  }

  const fallbackSites: BestFreeStreamingSite[] = getExtractSitesForType(type).map((s) => {
    let base = s.url;
    try {
      base = new URL(s.url).origin;
    } catch {
      // keep raw
    }
    return { id: s.id, name: s.name, url: s.url, base };
  });

  try {
    const res = await fetchWithTimeout(`https://www.bestfreestreaming.org/sites/${category}`, 8000);
    if (res.ok) {
      const html = await res.text();
      const sites = parseBfsSites(html);
      if (sites.length > 0) {
        const dir: BestFreeStreamingDirectory = {
          source: `https://www.bestfreestreaming.org/sites/${category}`,
          category,
          updatedAt: Date.now(),
          count: sites.length,
          sites,
        };
        BFS_CACHE.set(category, { at: Date.now(), dir });
        return dir;
      }
    }
  } catch {
    // use bundled list fallback
  }

  return {
    source: 'built-in mirror list',
    category,
    updatedAt: Date.now(),
    fromFallback: true,
    count: fallbackSites.length,
    sites: fallbackSites,
  };
}

function extractStreamsFromHtml(
  html: string,
  pageUrl: string,
  siteName: string
): ExtractedStream[] {
  const out: ExtractedStream[] = [];
  const seen = new Set<string>();
  const add = (url: string, kind: 'hls' | 'mp4' | 'embed', label: string, score: number) => {
    const clean = url.replace(/\\+/g, '').trim();
    if (!/^https?:\/\//i.test(clean) || seen.has(clean)) return;
    if (/\.(js|css|png|jpg|svg|webp|woff|ico)(\?|$)/i.test(clean)) return;
    seen.add(clean);
    out.push({
      id: `${siteName}-${out.length}-${clean.slice(-12)}`,
      provider: siteName,
      label,
      url: clean,
      kind,
      referer: pageUrl,
      score,
    });
  };

  for (const m of html.matchAll(M3U8_RE)) {
    add(m[0], 'hls', `${siteName} · HLS`, 95);
  }
  for (const m of html.matchAll(MP4_RE)) {
    add(m[0], 'mp4', `${siteName} · MP4`, 90);
  }
  for (const m of html.matchAll(EMBED_IFRAME_RE)) {
    const src = m[1];
    if (!/doubleclick|googlesyndication|facebook|twitter|youtube\.com\/embed/i.test(src)) {
      add(src, 'embed', `${siteName} · Embed`, 70);
    }
  }
  return out.slice(0, 8);
}

export async function nativeExtractSite(
  site: BestFreeStreamingSite,
  opts: {
    title: string;
    year?: number;
    type: MediaType;
    tmdbId?: number;
    anilistId?: number;
    malId?: number;
    season?: number;
    episode?: number;
  }
): Promise<{ site: BestFreeStreamingSite; streams: ExtractedStream[] }> {
  const q = encodeURIComponent(opts.title);
  const candidates = [`${site.base}/search?q=${q}`, `${site.base}/?s=${q}`];
  const streams: ExtractedStream[] = [];

  for (const url of candidates) {
    try {
      const res = await fetchWithTimeout(url, 6500);
      if (!res.ok) continue;
      const html = await res.text();
      streams.push(...extractStreamsFromHtml(html, url, site.name));
      if (streams.length > 0) break;
    } catch {
      // try next pattern
    }
  }
  return { site, streams };
}

export async function nativeUnwrapUrl(url: string): Promise<ExtractedStream[]> {
  if (/\.(m3u8)(\?|#|$)/i.test(url)) {
    return [
      {
        id: `direct-hls`,
        provider: 'Direct',
        label: 'Direct HLS stream',
        url,
        kind: 'hls',
        score: 100,
      },
    ];
  }
  if (/\.(mp4|mkv|webm)(\?|#|$)/i.test(url)) {
    return [
      {
        id: `direct-mp4`,
        provider: 'Direct',
        label: 'Direct video stream',
        url,
        kind: 'mp4',
        score: 100,
      },
    ];
  }
  const res = await fetchWithTimeout(url, 9000);
  if (!res.ok) {
    throw new Error(`Could not open page (HTTP ${res.status}).`);
  }
  const html = await res.text();
  const host = (() => {
    try {
      return new URL(url).hostname.replace(/^www\./, '');
    } catch {
      return 'Extracted';
    }
  })();
  return extractStreamsFromHtml(html, url, host);
}

export async function nativeExtractBatch(opts: {
  title: string;
  altTitles?: string[];
  year?: number;
  type: MediaType;
  tmdbId?: number;
  anilistId?: number;
  malId?: number;
  season?: number;
  episode?: number;
  mode?: 'bestfreestreaming' | 'registry';
  startIndex?: number;
  maxSites?: number;
  refresh?: boolean;
  siteIds?: string[];
}): Promise<ScrapeResponse> {
  const streams: ExtractedStream[] = [];
  const checkedProviders: string[] = [];
  const notes: string[] = [];

  let sites: BestFreeStreamingSite[] = [];
  if (opts.mode === 'registry' && opts.siteIds?.length) {
    const idSet = new Set(opts.siteIds);
    sites = getExtractSitesForType(opts.type)
      .filter((s) => idSet.has(s.id))
      .map((s) => ({
        id: s.id,
        name: s.name,
        url: s.url,
        base: new URL(s.url).origin,
      }));
  } else {
    const dir = await nativeBestFreeStreamingDirectory(opts.type, opts.refresh);
    const start = opts.startIndex ?? 0;
    sites = dir.sites.slice(start, start + (opts.maxSites ?? 8));
  }

  for (const site of sites) {
    checkedProviders.push(site.name);
    const res = await nativeExtractSite(site, opts);
    for (const s of res.streams) {
      if (!streams.some((x) => x.url === s.url)) {
        streams.push(s);
      }
    }
    if (streams.some((s) => s.kind !== 'embed')) break;
  }

  streams.sort((a, b) => b.score - a.score);
  return {
    streams,
    checkedProviders,
    notes,
    totalSites: sites.length,
    nextIndex: (opts.startIndex ?? 0) + checkedProviders.length,
  };
}

// ---------------------------------------------------------------------------
// Multi-index built-in Torrent Search (YTS + APIBay + Nyaa + EZTV)
// ---------------------------------------------------------------------------
export async function nativeTorrentSearch(opts: {
  title: string;
  altTitles?: string[];
  year?: number;
  type: MediaType;
  season?: number;
  episode?: number;
}): Promise<TorrentSearchResult[]> {
  const out: TorrentSearchResult[] = [];
  const seenHash = new Set<string>();
  const qParts = [opts.title];
  if (opts.type === 'series' && opts.season != null && opts.episode != null) {
    qParts.push(
      `S${String(opts.season).padStart(2, '0')}E${String(opts.episode).padStart(2, '0')}`
    );
  } else if (opts.type === 'anime' && opts.episode != null) {
    qParts.push(String(opts.episode).padStart(2, '0'));
  }
  const query = qParts.join(' ');

  const tasks: Array<Promise<void>> = [];

  if (opts.type === 'movie') {
    tasks.push(
      (async () => {
        try {
          const res = await fetchWithTimeout(
            `https://yts.mx/api/v2/list_movies.json?query_term=${encodeURIComponent(opts.title)}&limit=12`,
            7000
          );
          if (!res.ok) return;
          const json = (await res.json()) as {
            data?: {
              movies?: Array<{
                id: number;
                title_long: string;
                torrents?: Array<{
                  hash: string;
                  quality: string;
                  size: string;
                  seeds: number;
                  peers: number;
                }>;
              }>;
            };
          };
          for (const mv of json.data?.movies ?? []) {
            for (const t of mv.torrents ?? []) {
              const hash = t.hash.toLowerCase();
              if (seenHash.has(hash)) continue;
              seenHash.add(hash);
              out.push({
                id: `yts-${mv.id}-${hash}`,
                source: 'YTS',
                title: `${mv.title_long} [${t.quality}]`,
                infoHash: hash,
                magnet: buildMagnet(hash, mv.title_long),
                quality: t.quality,
                sizeLabel: t.size,
                seeds: t.seeds || 0,
                peers: t.peers || 0,
                score: (t.seeds || 0) + (t.quality === '1080p' ? 20 : 0),
              });
            }
          }
        } catch {
          // ignore
        }
      })()
    );
  }

  tasks.push(
    (async () => {
      try {
        const res = await fetchWithTimeout(
          `https://apibay.org/q.php?q=${encodeURIComponent(query)}&cat=200`,
          7000
        );
        if (!res.ok) return;
        const list = (await res.json()) as Array<{
          id: string;
          name: string;
          info_hash: string;
          seeders: string;
          leechers: string;
          size: string;
        }>;
        if (!Array.isArray(list)) return;
        for (const item of list.slice(0, 15)) {
          const hash = (item.info_hash || '').toLowerCase();
          if (!hash || /^0+$/.test(hash) || seenHash.has(hash)) continue;
          seenHash.add(hash);
          const bytes = Number(item.size || 0);
          const sizeLabel = bytes > 0 ? `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB` : '—';
          const seeds = Number(item.seeders || 0);
          out.push({
            id: `apibay-${item.id}`,
            source: 'APIBay',
            title: item.name,
            infoHash: hash,
            magnet: buildMagnet(hash, item.name),
            sizeLabel,
            seeds,
            peers: Number(item.leechers || 0),
            score: seeds,
          });
        }
      } catch {
        // ignore
      }
    })()
  );

  if (opts.type === 'anime') {
    tasks.push(
      (async () => {
        try {
          const res = await fetchWithTimeout(
            `https://nyaa.si/?page=rss&c=1_2&q=${encodeURIComponent(query)}`,
            7000
          );
          if (!res.ok) return;
          const xml = await res.text();
          const items = xml.match(/<item>[\s\S]*?<\/item>/gi) || [];
          for (const block of items.slice(0, 12)) {
            const title =
              block
                .match(/<title>(.*?)<\/title>/i)?.[1]
                ?.replace(/<!\[CDATA\[|\]\]>/g, '')
                .trim() || '';
            const hash =
              block
                .match(/<nyaa:infoHash>([a-fA-F0-9]{40})<\/nyaa:infoHash>/i)?.[1]
                ?.toLowerCase() || '';
            const seeds = Number(block.match(/<nyaa:seeders>(\d+)<\/nyaa:seeders>/i)?.[1] || 0);
            const peers = Number(block.match(/<nyaa:leechers>(\d+)<\/nyaa:leechers>/i)?.[1] || 0);
            const sizeLabel = block.match(/<nyaa:size>(.*?)<\/nyaa:size>/i)?.[1]?.trim() || '—';
            if (!hash || seenHash.has(hash)) continue;
            seenHash.add(hash);
            out.push({
              id: `nyaa-${hash}`,
              source: 'Nyaa',
              title: decodeHtmlEntity(title),
              infoHash: hash,
              magnet: buildMagnet(hash, title),
              sizeLabel,
              seeds,
              peers,
              score: seeds + 10,
            });
          }
        } catch {
          // ignore
        }
      })()
    );
  }

  await Promise.all(tasks);
  out.sort((a, b) => b.score - a.score);
  return out.slice(0, 25);
}
