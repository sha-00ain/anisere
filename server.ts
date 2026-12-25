import express from 'express';
import type { Request, Response } from 'express';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { Readable } from 'node:stream';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const PORT = Number(process.env.PORT || 3000);
const HOST = '0.0.0.0';
const TMDB_API_KEY = (process.env.TMDB_API_KEY || '').trim();
const APP_VERSION = (process.env.APP_VERSION || '0.7.0+8').trim();
const IS_PROD = process.env.NODE_ENV === 'production';

const BROWSER_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

const LIVE_SOURCES: Record<string, { kind: 'm3u' | 'json'; urls: string[]; seedFile?: string }> = {
  s1: {
    kind: 'm3u',
    urls: ['https://raw.githubusercontent.com/abusaeeidx/Mrgify-BDIX-IPTV/main/playlist.m3u'],
  },
  s2: {
    kind: 'json',
    urls: ['https://raw.githubusercontent.com/priofytv/Priofy-Data/main/live_tv.json'],
    seedFile: 'public/assets/live_tv_seed.json',
  },
  s3: {
    kind: 'm3u',
    urls: [
      'https://iptv-org.github.io/iptv/countries/bd.m3u',
      'https://iptv-org.github.io/iptv/categories/sports.m3u',
    ],
  },
};

function isHttpUrl(raw: string): boolean {
  try {
    const parsed = new URL(raw);
    return parsed.protocol === 'http:' || parsed.protocol === 'https:';
  } catch {
    return false;
  }
}

function isDisallowedMetadataHost(raw: string): boolean {
  try {
    const parsed = new URL(raw);
    const host = parsed.hostname.toLowerCase();
    // Block cloud metadata endpoints explicitly
    if (host === '169.254.169.254' || host === 'metadata.google.internal' || host === 'metadata') {
      return true;
    }
    return false;
  } catch {
    return true;
  }
}

async function fetchWithTimeout(url: string, init: RequestInit = {}, timeoutMs = 12000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, {
      ...init,
      signal: controller.signal,
      headers: {
        'User-Agent': BROWSER_UA,
        ...(init.headers || {}),
      },
    });
  } finally {
    clearTimeout(timer);
  }
}

function extractSplat(req: Request): string {
  const params = req.params as Record<string, string | string[] | undefined>;
  const raw = params.splat ?? params['0'] ?? '';
  if (Array.isArray(raw)) {
    return raw.join('/');
  }
  return raw;
}

const app = express();
app.use(express.json({ limit: '1mb' }));

// Public runtime config (never exposes secret values)
app.get('/api/config', (_req: Request, res: Response) => {
  res.json({
    appVersion: APP_VERSION,
    tmdbConfigured: TMDB_API_KEY.length > 0,
  });
});

// AniList GraphQL proxy
app.post('/api/anilist', async (req: Request, res: Response) => {
  try {
    const upstream = await fetchWithTimeout(
      'https://graphql.anilist.co',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify(req.body || {}),
      },
      12000
    );
    const data = await upstream.text();
    res.status(upstream.status).type('application/json').send(data);
  } catch (err) {
    const message = err instanceof Error ? err.message : 'AniList request failed';
    res.status(502).json({ error: message });
  }
});

// Jikan v4 proxy
app.get('/api/jikan/{*splat}', async (req: Request, res: Response) => {
  const subPath = extractSplat(req);
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  try {
    const upstream = await fetchWithTimeout(`https://api.jikan.moe/v4/${subPath}${qs}`, {
      headers: { Accept: 'application/json' },
    });
    const data = await upstream.text();
    res.status(upstream.status).type('application/json').send(data);
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Jikan request failed';
    res.status(502).json({ error: message });
  }
});

// Kitsu proxy
app.get('/api/kitsu/{*splat}', async (req: Request, res: Response) => {
  const subPath = extractSplat(req);
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  try {
    const upstream = await fetchWithTimeout(`https://kitsu.io/api/edge/${subPath}${qs}`, {
      headers: { Accept: 'application/vnd.api+json' },
    });
    const data = await upstream.text();
    res.status(upstream.status).type('application/json').send(data);
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Kitsu request failed';
    res.status(502).json({ error: message });
  }
});

// TVmaze proxy
app.get('/api/tvmaze/{*splat}', async (req: Request, res: Response) => {
  const subPath = extractSplat(req);
  const qs = req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : '';
  try {
    const upstream = await fetchWithTimeout(`https://api.tvmaze.com/${subPath}${qs}`, {
      headers: { Accept: 'application/json' },
    });
    const data = await upstream.text();
    res.status(upstream.status).type('application/json').send(data);
  } catch (err) {
    const message = err instanceof Error ? err.message : 'TVmaze request failed';
    res.status(502).json({ error: message });
  }
});

// TMDB v3 proxy (uses server-side TMDB_API_KEY env var only)
app.get('/api/tmdb/{*splat}', async (req: Request, res: Response) => {
  if (!TMDB_API_KEY) {
    res.status(503).json({
      error:
        'TMDB API key is missing. Set TMDB_API_KEY in the server environment to enable movies, TMDB series details, and dramas.',
      code: 'MISSING_API_KEY',
    });
    return;
  }
  const subPath = extractSplat(req);
  const target = new URL(`https://api.themoviedb.org/3/${subPath}`);
  const incoming = new URL(req.url, 'http://localhost');
  incoming.searchParams.forEach((value, key) => {
    if (key !== 'api_key') {
      target.searchParams.set(key, value);
    }
  });
  target.searchParams.set('api_key', TMDB_API_KEY);
  if (!target.searchParams.has('language')) {
    target.searchParams.set('language', 'en-US');
  }
  if (!target.searchParams.has('include_adult')) {
    target.searchParams.set('include_adult', 'false');
  }
  try {
    const upstream = await fetchWithTimeout(target.toString(), {
      headers: { Accept: 'application/json' },
    });
    const data = await upstream.text();
    res.status(upstream.status).type('application/json').send(data);
  } catch (err) {
    const message = err instanceof Error ? err.message : 'TMDB request failed';
    res.status(502).json({ error: message });
  }
});

// Live TV source playlist loader (with seed asset fallback for Source 2)
app.get('/api/live/source/:id', async (req: Request, res: Response) => {
  const sourceId = String(req.params.id || '');
  const def = LIVE_SOURCES[sourceId];
  if (!def) {
    res.status(404).json({ error: 'Unknown live TV source' });
    return;
  }

  const bodies: string[] = [];
  for (const url of def.urls) {
    try {
      const upstream = await fetchWithTimeout(url, {}, 15000);
      if (upstream.ok) {
        const text = await upstream.text();
        if (text.trim().length > 0) {
          bodies.push(text);
        }
      }
    } catch {
      // Try next URL or fallback
    }
  }

  if (bodies.length > 0) {
    res.json({
      sourceId,
      kind: def.kind,
      fromSeed: false,
      payloads: bodies,
    });
    return;
  }

  if (def.seedFile) {
    try {
      const seedPath = path.resolve(__dirname, def.seedFile);
      const seedText = await fs.readFile(seedPath, 'utf-8');
      res.json({
        sourceId,
        kind: def.kind,
        fromSeed: true,
        payloads: [seedText],
      });
      return;
    } catch {
      // Fall through to error
    }
  }

  res.status(502).json({ error: 'Could not download this source.' });
});

// Live TV stream probe (checks if stream URL responds)
app.post('/api/live/probe', async (req: Request, res: Response) => {
  const url = String(req.body?.url || '').trim();
  const headersObj =
    req.body?.headers && typeof req.body.headers === 'object' ? req.body.headers : {};
  if (!isHttpUrl(url) || isDisallowedMetadataHost(url)) {
    res.json({ alive: false, status: 0, error: 'Invalid URL' });
    return;
  }
  const safeHeaders: Record<string, string> = {};
  if (typeof headersObj.Referer === 'string') safeHeaders.Referer = headersObj.Referer;
  if (typeof headersObj['User-Agent'] === 'string')
    safeHeaders['User-Agent'] = headersObj['User-Agent'];

  try {
    const started = Date.now();
    const upstream = await fetchWithTimeout(
      url,
      {
        method: 'GET',
        headers: { ...safeHeaders, Range: 'bytes=0-1024' },
      },
      4500
    );
    const latencyMs = Date.now() - started;
    const alive = upstream.status >= 200 && upstream.status < 400;
    try {
      await upstream.body?.cancel();
    } catch {
      // ignore cancel errors
    }
    res.json({ alive, status: upstream.status, latencyMs });
  } catch {
    res.json({ alive: false, status: 0 });
  }
});

// BDIX server probe
app.post('/api/bdix/probe', async (req: Request, res: Response) => {
  const rawUrl = String(req.body?.url || '').trim();
  if (!isHttpUrl(rawUrl) || isDisallowedMetadataHost(rawUrl)) {
    res.json({ reachable: false, error: 'Invalid URL', kind: 'listing' });
    return;
  }
  const started = Date.now();
  try {
    const upstream = await fetchWithTimeout(rawUrl, { method: 'GET' }, 4500);
    const latencyMs = Date.now() - started;
    const text = (await upstream.text()).slice(0, 6000);
    const lower = text.toLowerCase();
    const isMediaServer =
      lower.includes('jellyfin') ||
      lower.includes('emby') ||
      rawUrl.includes(':8096') ||
      rawUrl.includes(':8920');
    const isListing =
      lower.includes('index of /') ||
      lower.includes('<a href=') ||
      upstream.headers.get('content-type')?.includes('text/html') === true;
    const reachable = upstream.status >= 200 && upstream.status < 500;
    const score = reachable ? Math.max(10, Math.min(100, Math.round(100 - latencyMs / 35))) : 0;
    res.json({
      reachable,
      latencyMs,
      statusCode: upstream.status,
      score,
      kind: isMediaServer ? 'mediaServer' : 'listing',
      serverHint: isMediaServer
        ? 'Jellyfin / Emby'
        : isListing
          ? 'HTTP Directory / Portal'
          : 'HTTP Server',
    });
  } catch (err) {
    const message = err instanceof Error && err.name === 'AbortError' ? 'Timed out' : 'Unreachable';
    res.json({
      reachable: false,
      latencyMs: Date.now() - started,
      score: 0,
      error: message,
      kind: 'listing',
    });
  }
});

// BDIX server inspector
app.post('/api/bdix/inspect', async (req: Request, res: Response) => {
  const rawUrl = String(req.body?.url || '').trim();
  if (!isHttpUrl(rawUrl) || isDisallowedMetadataHost(rawUrl)) {
    res.status(400).json({ error: 'Enter a valid http:// or https:// address.' });
    return;
  }
  const normalized = rawUrl.endsWith('/') ? rawUrl : `${rawUrl}/`;
  const started = Date.now();
  try {
    // Check Jellyfin/Emby System Info Public endpoint first
    let detectedKind: 'mediaServer' | 'listing' = 'listing';
    let summary = '';
    try {
      const infoRes = await fetchWithTimeout(`${normalized}System/Info/Public`, {}, 3500);
      if (infoRes.ok) {
        const infoText = await infoRes.text();
        if (infoText.includes('ServerName') && infoText.includes('Version')) {
          const parsed = JSON.parse(infoText) as {
            ServerName?: string;
            Version?: string;
            ProductName?: string;
          };
          detectedKind = 'mediaServer';
          summary = `${parsed.ProductName || 'Jellyfin/Emby'}: ${parsed.ServerName || 'Server'} (v${parsed.Version || '?'})`;
          res.json({
            url: normalized,
            reachable: true,
            latencyMs: Date.now() - started,
            kind: detectedKind,
            summary,
            statusCode: infoRes.status,
            linksFound: 0,
          });
          return;
        }
      }
    } catch {
      // Not a Jellyfin/Emby API server, proceed to HTML check
    }

    const upstream = await fetchWithTimeout(normalized, {}, 5000);
    const html = (await upstream.text()).slice(0, 30000);
    const lower = html.toLowerCase();
    const isDir = lower.includes('index of /') || lower.includes('<pre><a href=');
    const hrefMatches = html.match(/href\s*=\s*["']([^"']+)["']/gi) || [];
    const titleMatch = html.match(/<title[^>]*>([^<]+)<\/title>/i);
    const title = titleMatch ? titleMatch[1].trim() : '';

    if (isDir) {
      summary = `HTTP directory listing${title ? ` (${title})` : ''} · ${hrefMatches.length} links detected.`;
    } else if (lower.includes('jellyfin') || lower.includes('emby')) {
      detectedKind = 'mediaServer';
      summary = `Jellyfin/Emby web portal${title ? ` (${title})` : ''}.`;
    } else {
      summary = `Website / portal${title ? ` (${title})` : ''} · ${hrefMatches.length} links detected.`;
    }

    res.json({
      url: normalized,
      reachable: upstream.status >= 200 && upstream.status < 500,
      latencyMs: Date.now() - started,
      kind: detectedKind,
      summary,
      statusCode: upstream.status,
      linksFound: hrefMatches.length,
    });
  } catch (err) {
    const message =
      err instanceof Error && err.name === 'AbortError' ? 'Timed out' : 'Could not reach server';
    res.json({
      url: normalized,
      reachable: false,
      latencyMs: Date.now() - started,
      kind: 'listing',
      summary: message,
      error: message,
      linksFound: 0,
    });
  }
});

// ---------------------------------------------------------------------------
// Live TV HLS Relay Proxy (fixes keepalive/TCP drops like 0xdfb9b0bb & CORS)
// ---------------------------------------------------------------------------
function rewriteM3u8(body: string, baseUrl: string, referer?: string, ua?: string): string {
  const wrap = (rawRef: string): string => {
    const trimmed = rawRef.trim();
    if (!trimmed || trimmed.startsWith('data:')) return trimmed;
    try {
      const abs = new URL(trimmed, baseUrl).toString();
      if (!isHttpUrl(abs) || isDisallowedMetadataHost(abs)) return trimmed;
      const params = new URLSearchParams({ url: abs });
      if (referer) params.set('referer', referer);
      if (ua) params.set('ua', ua);
      return `/api/live/proxy?${params.toString()}`;
    } catch {
      return trimmed;
    }
  };

  return body
    .split(/\r?\n/)
    .map((line) => {
      const trimmed = line.trim();
      if (!trimmed) return line;
      if (trimmed.startsWith('#')) {
        // Rewrite URI="..." attributes inside #EXT-X-KEY, #EXT-X-MAP, #EXT-X-MEDIA, etc.
        return line.replace(/URI="([^"]+)"/gi, (_m, uri: string) => `URI="${wrap(uri)}"`);
      }
      return wrap(trimmed);
    })
    .join('\n');
}

async function fetchWithRetry(
  url: string,
  init: RequestInit,
  timeoutMs = 10000,
  retries = 2
): Promise<globalThis.Response> {
  let lastErr: unknown;
  for (let attempt = 0; attempt <= retries; attempt++) {
    try {
      const res = await fetchWithTimeout(url, init, timeoutMs);
      if (
        res.ok ||
        (res.status >= 400 && res.status < 500 && res.status !== 408 && res.status !== 429)
      ) {
        return res;
      }
      lastErr = new Error(`HTTP ${res.status}`);
      try {
        await res.body?.cancel();
      } catch {
        // ignore
      }
    } catch (err) {
      lastErr = err;
    }
    if (attempt < retries) {
      await new Promise((r) => setTimeout(r, 250 * (attempt + 1)));
    }
  }
  throw lastErr instanceof Error ? lastErr : new Error('Upstream request failed');
}

app.get('/api/live/proxy', async (req: Request, res: Response) => {
  const targetUrl = String(req.query.url || '').trim();
  const referer = typeof req.query.referer === 'string' ? req.query.referer.trim() : '';
  const ua = typeof req.query.ua === 'string' ? req.query.ua.trim() : '';
  if (!isHttpUrl(targetUrl) || isDisallowedMetadataHost(targetUrl)) {
    res.status(400).json({ error: 'Invalid URL' });
    return;
  }

  const headers: Record<string, string> = {
    'User-Agent': ua || BROWSER_UA,
    Accept: '*/*',
    Connection: 'close',
  };
  if (referer && isHttpUrl(referer)) {
    headers.Referer = referer;
    try {
      headers.Origin = new URL(referer).origin;
    } catch {
      // ignore
    }
  } else {
    try {
      headers.Referer = `${new URL(targetUrl).origin}/`;
    } catch {
      // ignore
    }
  }
  if (typeof req.headers.range === 'string') {
    headers.Range = req.headers.range;
  }

  try {
    const upstream = await fetchWithRetry(targetUrl, { method: 'GET', headers }, 11000, 2);
    const contentType = upstream.headers.get('content-type') || '';
    const isPlaylist =
      targetUrl.toLowerCase().includes('.m3u8') ||
      contentType.toLowerCase().includes('mpegurl') ||
      contentType.toLowerCase().includes('x-mpegurl');

    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Cache-Control', isPlaylist ? 'no-cache, no-store' : 'public, max-age=15');

    if (isPlaylist) {
      const text = await upstream.text();
      if (text.trim().startsWith('#EXTM3U')) {
        const rewritten = rewriteM3u8(
          text,
          upstream.url || targetUrl,
          referer || undefined,
          ua || undefined
        );
        res.status(upstream.status).type('application/vnd.apple.mpegurl').send(rewritten);
        return;
      }
      res
        .status(upstream.status)
        .type(contentType || 'text/plain')
        .send(text);
      return;
    }

    res.status(upstream.status);
    if (contentType) res.setHeader('Content-Type', contentType);
    const contentLength = upstream.headers.get('content-length');
    if (contentLength) res.setHeader('Content-Length', contentLength);
    const contentRange = upstream.headers.get('content-range');
    if (contentRange) res.setHeader('Content-Range', contentRange);
    const acceptRanges = upstream.headers.get('accept-ranges');
    if (acceptRanges) res.setHeader('Accept-Ranges', acceptRanges);

    if (upstream.body) {
      const nodeStream = Readable.fromWeb(
        upstream.body as unknown as import('node:stream/web').ReadableStream
      );
      nodeStream.on('error', () => {
        if (!res.headersSent) res.status(502).end();
        else res.end();
      });
      req.on('close', () => {
        nodeStream.destroy();
      });
      nodeStream.pipe(res);
    } else {
      const buf = Buffer.from(await upstream.arrayBuffer());
      res.send(buf);
    }
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Relay failed';
    if (!res.headersSent) {
      res.status(502).json({ error: message });
    } else {
      res.end();
    }
  }
});

// ---------------------------------------------------------------------------
// BDIX Directory Parsing, Deep Recursive Search & Range Streaming Proxy
// ---------------------------------------------------------------------------
const VIDEO_EXTS = ['.mp4', '.mkv', '.webm', '.avi', '.mov', '.m4v', '.m3u8', '.ts', '.flv'];

function isVideoFilename(name: string): boolean {
  const lower = name.toLowerCase().split('?')[0].split('#')[0];
  return VIDEO_EXTS.some((ext) => lower.endsWith(ext));
}

function decodeHtmlEntities(input: string): string {
  return input
    .replace(/&amp;/gi, '&')
    .replace(/&lt;/gi, '<')
    .replace(/&gt;/gi, '>')
    .replace(/&quot;/gi, '"')
    .replace(/&#39;/gi, "'")
    .replace(/&nbsp;/gi, ' ')
    .trim();
}

function safeDecode(raw: string): string {
  try {
    return decodeURIComponent(raw);
  } catch {
    return raw;
  }
}

interface ParsedLink {
  name: string;
  url: string;
  isDir: boolean;
  isVideo: boolean;
  sizeLabel?: string;
}

function parseDirectoryLinks(html: string, baseUrl: string): ParsedLink[] {
  const results: ParsedLink[] = [];
  const seen = new Set<string>();
  let origin = '';
  try {
    origin = new URL(baseUrl).origin;
  } catch {
    return results;
  }

  const re = /<a\s+[^>]*href\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))[^>]*>([\s\S]*?)<\/a>/gi;
  let match: RegExpExecArray | null;
  while ((match = re.exec(html)) !== null) {
    const rawHref = decodeHtmlEntities(match[1] ?? match[2] ?? match[3] ?? '').trim();
    const rawLabel = decodeHtmlEntities(
      (match[4] ?? '').replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ')
    );
    if (
      !rawHref ||
      rawHref.startsWith('#') ||
      rawHref.startsWith('javascript:') ||
      rawHref.startsWith('mailto:')
    ) {
      continue;
    }
    if (rawHref.startsWith('?')) continue; // Apache sort links like ?C=N;O=D
    if (rawHref === '../' || rawHref === './' || rawHref === '..') continue;
    const lowerLabel = rawLabel.toLowerCase();
    if (
      lowerLabel === 'parent directory' ||
      lowerLabel === 'name' ||
      lowerLabel === 'last modified' ||
      lowerLabel === 'size' ||
      lowerLabel === 'description'
    ) {
      continue;
    }

    let resolved: URL;
    try {
      resolved = new URL(rawHref, baseUrl);
    } catch {
      continue;
    }
    if (resolved.protocol !== 'http:' && resolved.protocol !== 'https:') continue;
    if (resolved.origin !== origin) continue; // Keep crawl strictly on the same BDIX host
    if (resolved.href === baseUrl) continue;
    // Prevent climbing upwards into parent directory
    const baseClean = baseUrl.split('?')[0].split('#')[0];
    if (
      rawHref.startsWith('/') &&
      !resolved.href.startsWith(baseClean) &&
      baseClean.length > origin.length + 1
    ) {
      // Allow root navigation only from server root
    }

    const abs = resolved.toString();
    if (seen.has(abs)) continue;
    seen.add(abs);

    const pathname = resolved.pathname;
    const isVideo = isVideoFilename(pathname);
    const hasNonVideoExt = !isVideo && /\.[a-z0-9]{2,5}$/i.test(pathname);
    const isDir = !isVideo && (pathname.endsWith('/') || !hasNonVideoExt);
    if (!isDir && !isVideo) continue;

    const cleanName =
      rawLabel && rawLabel !== '/' && rawLabel.length <= 140
        ? rawLabel.replace(/\/$/, '')
        : safeDecode(pathname.split('/').filter(Boolean).pop() || abs);

    results.push({
      name: cleanName,
      url: abs,
      isDir,
      isVideo,
    });
  }

  return results;
}

function normalizeTokenText(s: string): string {
  return safeDecode(s)
    .toLowerCase()
    .replace(/[._\-()[\]{}:,!?'"/\\]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

const STOP_WORDS = new Set([
  'the',
  'and',
  'for',
  'with',
  'from',
  'part',
  'season',
  'episode',
  'movie',
  'series',
  'vol',
]);

function buildTitleTokens(titles: string[]): string[] {
  const set = new Set<string>();
  for (const t of titles) {
    const clean = normalizeTokenText(t);
    for (const tok of clean.split(' ')) {
      if (tok.length >= 2 && !STOP_WORDS.has(tok)) {
        set.add(tok);
      }
    }
  }
  return Array.from(set);
}

const CATEGORY_HINTS: Record<string, string[]> = {
  movie: [
    'movie',
    'movies',
    'film',
    'films',
    'hollywood',
    'bollywood',
    'hindi',
    'english',
    'dual',
    'bangla',
    'south',
    'animation',
    '4k',
    '1080',
    '720',
    'bdrip',
    'web',
  ],
  series: [
    'series',
    'tv',
    'show',
    'shows',
    'web series',
    'drama',
    'kdrama',
    'korean',
    'season',
    'hindi',
    'english',
    'bangla',
  ],
  anime: ['anime', 'animation', 'cartoon', 'japan', 'japanese', 'sub', 'dub', 'ova', 'series'],
};

function scoreFolderPriority(
  name: string,
  url: string,
  tokens: string[],
  mediaType: string,
  year?: number,
  season?: number
): number {
  const text = normalizeTokenText(`${name} ${url.split('/').pop() || ''}`);
  let score = 0;

  let tokenHits = 0;
  for (const tok of tokens) {
    if (text.includes(tok)) tokenHits++;
  }
  if (tokens.length > 0 && tokenHits === tokens.length) {
    score += 120;
  } else if (tokenHits > 0) {
    score += tokenHits * 30;
  }

  if (year && text.includes(String(year))) {
    score += 22;
  }
  if (
    season &&
    (text.includes(`season ${season}`) ||
      text.includes(`s${String(season).padStart(2, '0')}`) ||
      text.includes(`s${season}`))
  ) {
    score += 35;
  }

  const hints = CATEGORY_HINTS[mediaType] || CATEGORY_HINTS.movie;
  for (const hint of hints) {
    if (text.includes(hint)) score += 10;
  }

  // First letter folder boost (e.g., /Movies/A/ or /M/)
  const firstChar = tokens[0]?.[0];
  if (firstChar && text === firstChar) {
    score += 18;
  }
  // Avoid irrelevant directories
  if (
    /(software|games?|iso|pc|android|apk|music|audio|mp3|ebook|books?|wallpapers?|tutorial|course|drivers?|fonts?|plugin)/i.test(
      text
    )
  ) {
    score -= 60;
  }
  return score;
}

function parseSeasonEpisodeFromName(name: string): { season?: number; episode?: number } {
  const sxe = name.match(/s(\d{1,2})[\s._-]*e(\d{1,3})/i);
  if (sxe) return { season: Number(sxe[1]), episode: Number(sxe[2]) };
  const xFmt = name.match(/\b(\d{1,2})x(\d{1,3})\b/i);
  if (xFmt) return { season: Number(xFmt[1]), episode: Number(xFmt[2]) };
  const ep = name.match(/\b(?:ep|episode|e)[\s._-]*(\d{1,3})\b/i);
  if (ep) return { episode: Number(ep[1]) };
  return {};
}

function scoreVideoMatch(
  fileName: string,
  fullUrl: string,
  titles: string[],
  tokens: string[],
  year?: number,
  season?: number,
  episode?: number
): { score: number; season?: number; episode?: number } {
  const normalizedName = normalizeTokenText(fileName);
  const normalizedPath = normalizeTokenText(fullUrl);
  let score = 0;

  for (const t of titles) {
    const clean = normalizeTokenText(t);
    if (clean.length >= 2 && normalizedName.includes(clean)) {
      score += 100;
      break;
    }
    if (clean.length >= 2 && normalizedPath.includes(clean)) {
      score += 75;
      break;
    }
  }

  let nameHits = 0;
  let pathHits = 0;
  for (const tok of tokens) {
    if (normalizedName.includes(tok)) nameHits++;
    if (normalizedPath.includes(tok)) pathHits++;
  }
  if (tokens.length > 0) {
    const ratio = Math.max(nameHits, pathHits) / tokens.length;
    if (ratio < 0.5 && score < 70) {
      return { score: 0 };
    }
    score += Math.round(ratio * 50) + nameHits * 8;
  }

  if (year && normalizedPath.includes(String(year))) {
    score += 20;
  }

  const se = parseSeasonEpisodeFromName(`${fileName} ${fullUrl}`);
  if (season != null && se.season === season) score += 28;
  if (episode != null && se.episode === episode) score += 45;
  if (episode != null && se.episode != null && se.episode !== episode) score -= 25;

  // Prefer playable formats in browsers
  if (/\.mp4$/i.test(fileName)) score += 12;
  else if (/\.m3u8$/i.test(fileName)) score += 10;
  else if (/\.webm$/i.test(fileName)) score += 8;
  else if (/\.mkv$/i.test(fileName)) score += 4;

  // Quality boost
  if (/1080p/i.test(fileName)) score += 5;
  else if (/720p/i.test(fileName)) score += 3;

  return { score, season: se.season, episode: se.episode };
}

interface BdixServerInput {
  name: string;
  baseUrl: string;
  paths?: string[];
  kind?: 'listing' | 'mediaServer';
  username?: string;
  password?: string;
}

interface BdixSearchMatch {
  serverName: string;
  serverUrl: string;
  title: string;
  url: string;
  kind: 'listing' | 'mediaServer';
  pathLabel: string;
  score: number;
  season?: number;
  episode?: number;
}

async function searchJellyfinServer(
  server: BdixServerInput,
  titles: string[],
  tokens: string[],
  year?: number,
  season?: number,
  episode?: number
): Promise<BdixSearchMatch[]> {
  const base = server.baseUrl.endsWith('/') ? server.baseUrl : `${server.baseUrl}/`;
  const term = encodeURIComponent(titles[0] || '');
  if (!term) return [];

  const matches: BdixSearchMatch[] = [];
  let token = '';
  if (server.username) {
    try {
      const authRes = await fetchWithTimeout(
        `${base}Users/AuthenticateByName`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Emby-Authorization':
              'MediaBrowser Client="AniSere", Device="Web", DeviceId="anisere-web", Version="1.0"',
          },
          body: JSON.stringify({ Username: server.username, Pw: server.password || '' }),
        },
        3500
      );
      if (authRes.ok) {
        const authJson = (await authRes.json()) as { AccessToken?: string };
        token = authJson.AccessToken || '';
      }
    } catch {
      // Proceed unauthenticated
    }
  }

  const headers: Record<string, string> = { Accept: 'application/json' };
  if (token) headers['X-Emby-Token'] = token;

  try {
    const res = await fetchWithTimeout(
      `${base}Items?SearchTerm=${term}&Recursive=true&IncludeItemTypes=Movie,Episode,Video&Limit=25&Fields=Path,ParentIndexNumber,IndexNumber,SeriesName`,
      { headers },
      4500
    );
    if (!res.ok) return matches;
    const json = (await res.json()) as {
      Items?: Array<{
        Id?: string;
        Name?: string;
        SeriesName?: string;
        ParentIndexNumber?: number;
        IndexNumber?: number;
        ProductionYear?: number;
      }>;
    };
    for (const item of json.Items || []) {
      if (!item.Id) continue;
      const display = item.SeriesName
        ? `${item.SeriesName} S${String(item.ParentIndexNumber ?? 1).padStart(2, '0')}E${String(item.IndexNumber ?? 1).padStart(2, '0')} - ${item.Name || ''}`
        : item.Name || 'Video';
      const scored = scoreVideoMatch(display, display, titles, tokens, year, season, episode);
      if (scored.score < 35) continue;
      const apiKeyParam = token ? `&api_key=${encodeURIComponent(token)}` : '';
      matches.push({
        serverName: server.name,
        serverUrl: base,
        title: display,
        url: `${base}Videos/${item.Id}/stream?static=true${apiKeyParam}`,
        kind: 'mediaServer',
        pathLabel: item.SeriesName ? `${item.SeriesName} (Jellyfin/Emby)` : 'Jellyfin/Emby',
        score:
          scored.score + (item.ProductionYear && year && item.ProductionYear === year ? 20 : 0),
        season: item.ParentIndexNumber ?? scored.season,
        episode: item.IndexNumber ?? scored.episode,
      });
    }
  } catch {
    // ignore server failure
  }
  return matches;
}

async function crawlHttpListingServer(
  server: BdixServerInput,
  titles: string[],
  tokens: string[],
  mediaType: string,
  year?: number,
  season?: number,
  episode?: number
): Promise<BdixSearchMatch[]> {
  const base = server.baseUrl.endsWith('/') ? server.baseUrl : `${server.baseUrl}/`;
  const startPaths = server.paths && server.paths.length > 0 ? server.paths : ['/'];
  const visited = new Set<string>();
  const queue: Array<{ url: string; depth: number; priority: number }> = [];

  for (const p of startPaths) {
    try {
      const startUrl = new URL(p, base).toString();
      if (isHttpUrl(startUrl) && !isDisallowedMetadataHost(startUrl) && !visited.has(startUrl)) {
        visited.add(startUrl);
        queue.push({ url: startUrl, depth: 0, priority: 50 });
      }
    } catch {
      // ignore invalid path
    }
  }

  const matches: BdixSearchMatch[] = [];
  const deadline = Date.now() + 9500;
  const maxPages = 32;
  const maxDepth = 5;
  let pagesFetched = 0;

  while (
    queue.length > 0 &&
    pagesFetched < maxPages &&
    Date.now() < deadline &&
    matches.length < 18
  ) {
    // Sort by highest folder score first so we dive into relevant nested folders immediately
    queue.sort((a, b) => b.priority - a.priority);
    const batch = queue.splice(0, Math.min(4, maxPages - pagesFetched));
    pagesFetched += batch.length;

    const results = await Promise.all(
      batch.map(async (entry) => {
        try {
          const res = await fetchWithTimeout(entry.url, { headers: { Connection: 'close' } }, 3500);
          if (!res.ok) return { entry, links: [] as ParsedLink[] };
          const ct = (res.headers.get('content-type') || '').toLowerCase();
          if (!ct.includes('html') && !ct.includes('text'))
            return { entry, links: [] as ParsedLink[] };
          const html = (await res.text()).slice(0, 120000);
          return { entry, links: parseDirectoryLinks(html, res.url || entry.url) };
        } catch {
          return { entry, links: [] as ParsedLink[] };
        }
      })
    );

    for (const { entry, links } of results) {
      for (const link of links) {
        if (link.isVideo) {
          const scored = scoreVideoMatch(
            link.name,
            link.url,
            titles,
            tokens,
            year,
            season,
            episode
          );
          if (scored.score >= 55) {
            const pathLabel = safeDecode(new URL(link.url).pathname).replace(/^\//, '');
            matches.push({
              serverName: server.name,
              serverUrl: base,
              title: link.name,
              url: link.url,
              kind: 'listing',
              pathLabel,
              score: scored.score,
              season: scored.season,
              episode: scored.episode,
            });
          }
        } else if (link.isDir && entry.depth < maxDepth && !visited.has(link.url)) {
          visited.add(link.url);
          const priority = scoreFolderPriority(
            link.name,
            link.url,
            tokens,
            mediaType,
            year,
            season
          );
          if (priority >= -20) {
            queue.push({ url: link.url, depth: entry.depth + 1, priority });
          }
        }
      }
    }
  }

  return matches;
}

app.post('/api/bdix/browse', async (req: Request, res: Response) => {
  const rawUrl = String(req.body?.url || '').trim();
  if (!isHttpUrl(rawUrl) || isDisallowedMetadataHost(rawUrl)) {
    res.status(400).json({ error: 'Enter a valid http:// or https:// address.' });
    return;
  }
  const target = rawUrl.endsWith('/') ? rawUrl : `${rawUrl}/`;
  try {
    const upstream = await fetchWithTimeout(target, { headers: { Connection: 'close' } }, 6500);
    if (!upstream.ok) {
      res.status(upstream.status).json({ error: `Server returned HTTP ${upstream.status}` });
      return;
    }
    const html = (await upstream.text()).slice(0, 200000);
    const links = parseDirectoryLinks(html, upstream.url || target);
    const dirs = links
      .filter((l) => l.isDir)
      .sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
    const videos = links
      .filter((l) => l.isVideo)
      .sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
    res.json({
      url: upstream.url || target,
      entries: [...dirs, ...videos],
    });
  } catch (err) {
    const message =
      err instanceof Error && err.name === 'AbortError'
        ? 'Timed out reaching server.'
        : 'Could not load directory.';
    res.status(502).json({ error: message });
  }
});

app.post('/api/bdix/search', async (req: Request, res: Response) => {
  const serversRaw = Array.isArray(req.body?.servers)
    ? (req.body.servers as BdixServerInput[])
    : [];
  const primaryTitle = String(req.body?.title || '').trim();
  const altTitles = Array.isArray(req.body?.altTitles)
    ? req.body.altTitles.filter(
        (t: unknown): t is string => typeof t === 'string' && t.trim().length > 0
      )
    : [];
  const year = typeof req.body?.year === 'number' ? req.body.year : undefined;
  const mediaType = typeof req.body?.type === 'string' ? req.body.type : 'movie';
  const season = typeof req.body?.season === 'number' ? req.body.season : undefined;
  const episode = typeof req.body?.episode === 'number' ? req.body.episode : undefined;

  if (!primaryTitle) {
    res.status(400).json({ error: 'Missing media title.' });
    return;
  }

  const validServers = serversRaw
    .filter(
      (s) =>
        s &&
        typeof s.baseUrl === 'string' &&
        isHttpUrl(s.baseUrl) &&
        !isDisallowedMetadataHost(s.baseUrl)
    )
    .slice(0, 12);

  if (validServers.length === 0) {
    res.json({ matches: [], searchedServers: 0 });
    return;
  }

  const titles = [primaryTitle, ...altTitles].filter(Boolean);
  const tokens = buildTitleTokens(titles);

  const serverResults = await Promise.all(
    validServers.map(async (server) => {
      if (server.kind === 'mediaServer') {
        return searchJellyfinServer(server, titles, tokens, year, season, episode);
      }
      return crawlHttpListingServer(server, titles, tokens, mediaType, year, season, episode);
    })
  );

  const deduped = new Map<string, BdixSearchMatch>();
  for (const list of serverResults) {
    for (const m of list) {
      const existing = deduped.get(m.url);
      if (!existing || m.score > existing.score) {
        deduped.set(m.url, m);
      }
    }
  }

  const matches = Array.from(deduped.values())
    .sort((a, b) => b.score - a.score)
    .slice(0, 40);

  res.json({
    matches,
    searchedServers: validServers.length,
  });
});

// Range-capable streaming proxy for BDIX HTTP video files (solves HTTPS mixed content & CORS)
app.get('/api/bdix/stream', async (req: Request, res: Response) => {
  const targetUrl = String(req.query.url || '').trim();
  const referer = typeof req.query.referer === 'string' ? req.query.referer.trim() : '';
  if (!isHttpUrl(targetUrl) || isDisallowedMetadataHost(targetUrl)) {
    res.status(400).json({ error: 'Invalid URL' });
    return;
  }

  const headers: Record<string, string> = {
    'User-Agent': BROWSER_UA,
    Accept: '*/*',
    Connection: 'close',
  };
  if (referer && isHttpUrl(referer)) {
    headers.Referer = referer;
    try {
      headers.Origin = new URL(referer).origin;
    } catch {
      // ignore
    }
  }
  if (typeof req.headers.range === 'string') {
    headers.Range = req.headers.range;
  }

  try {
    const upstream = await fetchWithTimeout(targetUrl, { method: 'GET', headers }, 20000);
    res.status(upstream.status);
    res.setHeader('Access-Control-Allow-Origin', '*');
    const ct = upstream.headers.get('content-type');
    if (ct) res.setHeader('Content-Type', ct);
    else if (targetUrl.toLowerCase().endsWith('.mp4')) res.setHeader('Content-Type', 'video/mp4');
    else if (targetUrl.toLowerCase().endsWith('.mkv'))
      res.setHeader('Content-Type', 'video/x-matroska');
    else if (targetUrl.toLowerCase().endsWith('.m3u8'))
      res.setHeader('Content-Type', 'application/vnd.apple.mpegurl');

    const contentLength = upstream.headers.get('content-length');
    if (contentLength) res.setHeader('Content-Length', contentLength);
    const contentRange = upstream.headers.get('content-range');
    if (contentRange) res.setHeader('Content-Range', contentRange);
    const acceptRanges = upstream.headers.get('accept-ranges') || 'bytes';
    res.setHeader('Accept-Ranges', acceptRanges);

    if (upstream.body) {
      const nodeStream = Readable.fromWeb(
        upstream.body as unknown as import('node:stream/web').ReadableStream
      );
      nodeStream.on('error', () => {
        if (!res.headersSent) res.status(502).end();
        else res.end();
      });
      req.on('close', () => {
        nodeStream.destroy();
      });
      nodeStream.pipe(res);
    } else {
      res.end();
    }
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Stream failed';
    if (!res.headersSent) {
      res.status(502).json({ error: message });
    } else {
      res.end();
    }
  }
});

// ---------------------------------------------------------------------------
// Media Source Extractor & Link Unwrapper (MovieBox / direct HLS / MP4)
// ---------------------------------------------------------------------------
interface ExtractedStreamItem {
  id: string;
  provider: string;
  label: string;
  url: string;
  kind: 'hls' | 'mp4' | 'embed';
  quality?: string;
  audio?: string;
  referer?: string;
  subtitles?: Array<{ label: string; url: string; lang?: string }>;
  score: number;
}

function unpackDeanEdwards(source: string): string {
  const regex =
    /eval\(function\(p,a,c,k,e,[dr]\)\{[\s\S]*?\}\('([\s\S]*?)',\s*(\d+),\s*(\d+),\s*'([\s\S]*?)'\.split\('\|'\)/gi;
  let unpacked = '';
  let m: RegExpExecArray | null;
  while ((m = regex.exec(source)) !== null) {
    const payload = m[1];
    const radix = Number(m[2]);
    const count = Number(m[3]);
    const dict = m[4].split('|');
    if (
      !Number.isFinite(radix) ||
      radix < 2 ||
      radix > 36 ||
      !Number.isFinite(count) ||
      count > 20000
    ) {
      continue;
    }
    const baseEncode = (num: number): string => num.toString(radix);
    const expanded = payload.replace(/\b\w+\b/g, (word) => {
      const idx = Number.parseInt(word, radix);
      if (Number.isFinite(idx) && idx >= 0 && idx < dict.length && dict[idx]) {
        return dict[idx];
      }
      return baseEncode(idx) === word ? word : word;
    });
    unpacked += `\n${expanded}`;
  }
  return unpacked;
}

function extractDirectUrlsFromText(
  text: string,
  baseUrl: string,
  provider: string
): ExtractedStreamItem[] {
  const combined = `${text}\n${unpackDeanEdwards(text)}`;
  const results: ExtractedStreamItem[] = [];
  const seen = new Set<string>();
  const mediaRegex = /https?:\/\/[^\s"'<>\\`]+?\.(?:m3u8|mp4|webm|mpd)(?:\?[^\s"'<>\\`]*)?/gi;
  let match: RegExpExecArray | null;
  while ((match = mediaRegex.exec(combined)) !== null) {
    const raw = match[0]
      .replace(/\\u0026/gi, '&')
      .replace(/\\\//g, '/')
      .trim();
    if (seen.has(raw) || !isHttpUrl(raw) || isDisallowedMetadataHost(raw)) continue;
    if (
      /(favicon|logo|banner|thumb|trailer|preview|sprite|analytics|ads?\.|doubleclick)/i.test(raw)
    )
      continue;
    seen.add(raw);
    const isHls = /\.m3u8(\?|$)/i.test(raw);
    const qualityMatch = raw.match(/(2160p|1080p|720p|480p|360p|4k)/i);
    const quality = qualityMatch ? qualityMatch[1].toUpperCase() : undefined;
    results.push({
      id: `${provider}-${results.length}-${raw.slice(-16)}`,
      provider,
      label: `${provider}${quality ? ` · ${quality}` : ''} (${isHls ? 'HLS' : 'MP4'})`,
      url: raw,
      kind: isHls ? 'hls' : 'mp4',
      quality,
      referer: baseUrl,
      score: (isHls ? 90 : 95) + (quality === '1080P' ? 12 : quality === '720P' ? 8 : 0),
    });
  }
  return results;
}

async function scrapeMovieBox(
  title: string,
  year: number | undefined,
  type: string,
  season: number,
  episode: number
): Promise<ExtractedStreamItem[]> {
  const out: ExtractedStreamItem[] = [];
  const hosts = ['https://moviebox.ng', 'https://h5.aoneroom.com', 'https://moviebox.ph'];
  for (const host of hosts) {
    try {
      const searchUrl = `${host}/wefeed-h5-bff/web/subject/search`;
      const searchRes = await fetchWithTimeout(
        searchUrl,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Accept: 'application/json',
            Origin: host,
            Referer: `${host}/`,
          },
          body: JSON.stringify({
            keyword: title,
            page: 1,
            perPage: 10,
            subjectType: type === 'movie' ? 1 : 2,
          }),
        },
        6000
      );
      if (!searchRes.ok) continue;
      const json = (await searchRes.json()) as {
        data?: {
          items?: Array<{
            subjectId?: string;
            title?: string;
            detailPath?: string;
            releaseDate?: string;
            subjectType?: number;
          }>;
        };
      };
      const items = json.data?.items || [];
      if (items.length === 0) continue;

      const tokens = buildTitleTokens([title]);
      const scored = items
        .map((item) => {
          const t = item.title || '';
          const rYear = item.releaseDate ? Number(item.releaseDate.slice(0, 4)) : undefined;
          let score = scoreVideoMatch(t, t, [title], tokens, year).score;
          if (year && rYear && Math.abs(year - rYear) <= 1) score += 25;
          return { item, score };
        })
        .sort((a, b) => b.score - a.score);

      const best = scored[0]?.item;
      if (!best?.subjectId) continue;

      const se = type === 'movie' ? 0 : Math.max(1, season);
      const ep = type === 'movie' ? 0 : Math.max(1, episode);
      const detailPath = best.detailPath || '';
      const playUrl = `${host}/wefeed-h5-bff/web/subject/play?subjectId=${encodeURIComponent(
        best.subjectId
      )}&se=${se}&ep=${ep}&detailPath=${encodeURIComponent(detailPath)}`;

      const playRes = await fetchWithTimeout(
        playUrl,
        {
          headers: {
            Accept: 'application/json',
            Referer: `${host}/movies/${detailPath}`,
            Origin: host,
          },
        },
        6000
      );
      if (!playRes.ok) continue;
      const playJson = (await playRes.json()) as {
        data?: {
          streams?: Array<{
            url?: string;
            resolutions?: string | number;
            format?: string;
            codecName?: string;
          }>;
          hls?: Array<{ url?: string; resolutions?: string | number }>;
          captions?: Array<{ url?: string; lan?: string; lanName?: string }>;
        };
      };
      const captions = (playJson.data?.captions || [])
        .filter((c) => c.url && isHttpUrl(c.url))
        .map((c) => ({
          label: c.lanName || c.lan || 'Subtitle',
          url: c.url!,
          lang: c.lan,
        }));

      for (const s of playJson.data?.streams || []) {
        if (!s.url || !isHttpUrl(s.url) || isDisallowedMetadataHost(s.url)) continue;
        const isHls = s.url.toLowerCase().includes('.m3u8');
        const resLabel = s.resolutions ? `${s.resolutions}p` : undefined;
        out.push({
          id: `moviebox-${out.length}`,
          provider: 'MovieBox',
          label: `MovieBox${resLabel ? ` · ${resLabel}` : ''} (${isHls ? 'HLS' : 'MP4'})`,
          url: s.url,
          kind: isHls ? 'hls' : 'mp4',
          quality: resLabel,
          referer: `${host}/`,
          subtitles: captions.length > 0 ? captions : undefined,
          score:
            115 +
            (String(s.resolutions) === '1080' ? 15 : String(s.resolutions) === '720' ? 10 : 0),
        });
      }
      for (const s of playJson.data?.hls || []) {
        if (!s.url || !isHttpUrl(s.url) || isDisallowedMetadataHost(s.url)) continue;
        const resLabel = s.resolutions ? `${s.resolutions}p` : undefined;
        out.push({
          id: `moviebox-hls-${out.length}`,
          provider: 'MovieBox',
          label: `MovieBox${resLabel ? ` · ${resLabel}` : ''} (HLS)`,
          url: s.url,
          kind: 'hls',
          quality: resLabel,
          referer: `${host}/`,
          subtitles: captions.length > 0 ? captions : undefined,
          score: 112,
        });
      }
      if (out.length > 0) return out;
    } catch {
      // Try next MovieBox mirror
    }
  }
  return out;
}

app.post('/api/sources/unwrap', async (req: Request, res: Response) => {
  const targetUrl = String(req.body?.url || '').trim();
  if (!isHttpUrl(targetUrl) || isDisallowedMetadataHost(targetUrl)) {
    res.status(400).json({ error: 'Enter a valid http:// or https:// URL.' });
    return;
  }

  // Direct video URL
  if (/\.(m3u8|mp4|webm|mkv|mov)(\?|$)/i.test(targetUrl)) {
    const isHls = /\.m3u8(\?|$)/i.test(targetUrl);
    res.json({
      streams: [
        {
          id: 'direct-0',
          provider: 'Direct',
          label: isHls ? 'Direct HLS stream' : 'Direct video stream',
          url: targetUrl,
          kind: isHls ? 'hls' : 'mp4',
          score: 120,
        },
      ],
    });
    return;
  }

  try {
    const pageRes = await fetchWithTimeout(
      targetUrl,
      { headers: { Referer: `${new URL(targetUrl).origin}/`, Accept: 'text/html,*/*' } },
      9000
    );
    const html = (await pageRes.text()).slice(0, 400000);
    const finalUrl = pageRes.url || targetUrl;
    const host = new URL(finalUrl).hostname.replace(/^www\./, '');
    const found = extractDirectUrlsFromText(html, finalUrl, host);

    // 1-level iframe unwrap if no direct streams found
    if (found.length === 0) {
      const iframeRegex = /<iframe[^>]+src\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))/gi;
      const iframes: string[] = [];
      let m: RegExpExecArray | null;
      while ((m = iframeRegex.exec(html)) !== null && iframes.length < 4) {
        const rawSrc = decodeHtmlEntities(m[1] ?? m[2] ?? m[3] ?? '').trim();
        if (!rawSrc || rawSrc.startsWith('data:') || rawSrc.startsWith('about:')) continue;
        try {
          const abs = new URL(rawSrc, finalUrl).toString();
          if (isHttpUrl(abs) && !isDisallowedMetadataHost(abs) && !iframes.includes(abs)) {
            iframes.push(abs);
          }
        } catch {
          // ignore
        }
      }

      const nestedResults = await Promise.all(
        iframes.map(async (iframeUrl) => {
          try {
            const subRes = await fetchWithTimeout(
              iframeUrl,
              { headers: { Referer: finalUrl, Accept: 'text/html,*/*' } },
              6000
            );
            const subHtml = (await subRes.text()).slice(0, 250000);
            const subStreams = extractDirectUrlsFromText(
              subHtml,
              iframeUrl,
              new URL(iframeUrl).hostname
            );
            if (subStreams.length > 0) return subStreams;
            return [
              {
                id: `iframe-${iframeUrl.slice(-14)}`,
                provider: new URL(iframeUrl).hostname.replace(/^www\./, ''),
                label: `Clean iframe · ${new URL(iframeUrl).hostname.replace(/^www\./, '')}`,
                url: iframeUrl,
                kind: 'embed' as const,
                referer: finalUrl,
                score: 40,
              },
            ];
          } catch {
            return [] as ExtractedStreamItem[];
          }
        })
      );
      for (const arr of nestedResults) found.push(...arr);
    }

    const dedup = new Map<string, ExtractedStreamItem>();
    for (const s of found) {
      if (!dedup.has(s.url) || s.score > (dedup.get(s.url)?.score ?? 0)) dedup.set(s.url, s);
    }
    res.json({ streams: Array.from(dedup.values()).sort((a, b) => b.score - a.score) });
  } catch (err) {
    res
      .status(502)
      .json({ error: err instanceof Error ? err.message : 'Failed to extract media from link.' });
  }
});

const EXTRACT_SITE_REGISTRY: Array<{
  id: string;
  name: string;
  base: string;
  category: 'movie_series' | 'anime' | 'both';
}> = [
  { id: 'moviebox', name: 'MovieBox', base: 'https://moviebox.ng', category: 'both' },
  { id: 'megaplay', name: 'MegaPlay', base: 'https://megaplay.buzz', category: 'anime' },
  { id: 'vidsrc-icu', name: 'VidSrc.icu', base: 'https://vidsrc.icu', category: 'both' },
  { id: 'movy', name: 'Movy.sx', base: 'https://www.movy.sx', category: 'movie_series' },
  { id: 'cinejoy', name: 'CineJoy', base: 'https://cinejoy.pk', category: 'movie_series' },
  { id: '7movies-ac', name: '7Movies.ac', base: 'https://7movies.ac', category: 'movie_series' },
  { id: '7movies-ws', name: '7Movies.ws', base: 'https://7movies.ws', category: 'movie_series' },
  { id: 'atlantic', name: 'Atlantic', base: 'https://atlantic.st', category: 'movie_series' },
  {
    id: 'shuttletv-su',
    name: 'ShuttleTV.su',
    base: 'https://shuttletv.su',
    category: 'movie_series',
  },
  {
    id: 'shuttletv-pk',
    name: 'ShuttleTV.pk',
    base: 'https://shuttletv.pk',
    category: 'movie_series',
  },
  {
    id: 'shuttletv-me',
    name: 'ShuttleTV.me',
    base: 'https://shuttletv.me',
    category: 'movie_series',
  },
  { id: 'flystream', name: 'FlyStream', base: 'https://flystream.net', category: 'movie_series' },
  { id: 'vivarium', name: 'Vivarium', base: 'https://vivarium.su', category: 'movie_series' },
  {
    id: 'rivestream-app',
    name: 'RiveStream.app',
    base: 'https://www.rivestream.app',
    category: 'both',
  },
  { id: 'rivestream-ru', name: 'RiveStream.ru', base: 'https://rivestream.ru', category: 'both' },
  {
    id: 'rivestream-win',
    name: 'RiveStream.win',
    base: 'https://rivestream.win',
    category: 'both',
  },
  {
    id: 'corsflix-watch',
    name: 'CorsFlix Watch',
    base: 'https://watch.corsflix.net',
    category: 'movie_series',
  },
  {
    id: 'corsflix-net',
    name: 'CorsFlix.net',
    base: 'https://corsflix.net',
    category: 'movie_series',
  },
  {
    id: 'corsflix-dpdns',
    name: 'CorsFlix Alt',
    base: 'https://watch.corsflix.dpdns.org',
    category: 'movie_series',
  },
  { id: 'flixer-gd', name: 'Flixer.gd', base: 'https://flixer.gd', category: 'movie_series' },
  { id: 'flixer-su', name: 'Flixer.su', base: 'https://flixer.su', category: 'movie_series' },
  { id: 'flixer-cx', name: 'Flixer.cx', base: 'https://flixer.cx', category: 'movie_series' },
  { id: 'hexa', name: 'Hexa.su', base: 'https://hexa.su', category: 'movie_series' },
  { id: 'meowtv', name: 'MeowTV', base: 'https://meowtv.ru', category: 'movie_series' },
  {
    id: 'flickystream',
    name: 'FlickyStream',
    base: 'https://flickystream.mov',
    category: 'movie_series',
  },
  { id: 'arrowtv', name: 'ArrowTV', base: 'https://arrowtv.net', category: 'movie_series' },
  { id: 'neonflix', name: 'NeonFlix', base: 'https://neonflix.st', category: 'movie_series' },
  { id: 'flikhub', name: 'FlikHub', base: 'https://www.flikhub.net', category: 'movie_series' },
  { id: 'chillflix', name: 'ChillFlix', base: 'https://chillflix.lol', category: 'movie_series' },
  { id: 'vuflix', name: 'VuFlix', base: 'https://vuflix.co', category: 'movie_series' },
  { id: 'toflix', name: 'ToFlix', base: 'https://toflix.co', category: 'movie_series' },
  { id: 'cinelite', name: 'CineLite', base: 'https://cinelite.xyz', category: 'movie_series' },
  { id: 'streamo', name: 'Streamo', base: 'https://streamo.st', category: 'movie_series' },
  { id: 'dulo', name: 'Dulo.mov', base: 'https://dulo.mov', category: 'movie_series' },
  { id: 'movienight', name: 'MovieNight', base: 'https://movienig.ht', category: 'movie_series' },
  {
    id: 'way2movies-beta',
    name: 'Way2Movies Beta',
    base: 'https://beta.way2movies.live',
    category: 'movie_series',
  },
  {
    id: 'way2movies',
    name: 'Way2Movies',
    base: 'https://way2movies.live',
    category: 'movie_series',
  },
  { id: 'reelix', name: 'Reelix', base: 'https://reelix.ac', category: 'movie_series' },
  { id: 'coreflix', name: 'CoreFlix', base: 'https://coreflix.tv', category: 'movie_series' },
  { id: 'spacedom', name: 'SpaceDom', base: 'https://spacedom.live', category: 'movie_series' },
  { id: '0neko', name: '0neko', base: 'https://0neko.cc', category: 'anime' },
  { id: '123animes', name: '123animes', base: 'https://w1.123animes.ru', category: 'anime' },
  { id: '1anime', name: '1anime', base: 'https://1anime.app', category: 'anime' },
  { id: '2dhive', name: '2dhive', base: 'https://2dhive.com', category: 'anime' },
  { id: '4animo', name: '4animo', base: 'https://4animo.xyz', category: 'anime' },
  { id: '9ime', name: '9ime', base: 'https://9ime.live', category: 'anime' },
  { id: 'acgrip', name: 'acg.rip', base: 'https://acg.rip', category: 'anime' },
  { id: 'allmanga', name: 'AllManga', base: 'https://allmanga.to', category: 'anime' },
  { id: 'anidl', name: 'AniDL', base: 'https://anidl.org', category: 'anime' },
  { id: 'anikage', name: 'AniKage', base: 'https://anikage.cc', category: 'anime' },
  { id: 'anirena', name: 'AniRena', base: 'https://www.anirena.com', category: 'anime' },
  { id: 'anisurge', name: 'AniSurge', base: 'https://anisurge.lol', category: 'anime' },
  { id: 'anitube', name: 'AniTube', base: 'https://anitube.in.ua', category: 'anime' },
  { id: 'anichan', name: 'AniChan', base: 'https://anichan.to', category: 'anime' },
  { id: 'anicloud', name: 'AniCloud', base: 'https://anicloud.xyz', category: 'anime' },
  { id: 'anidoor', name: 'AniDoor', base: 'https://anidoor.me', category: 'anime' },
];

// ---------------------------------------------------------------------------
// Dynamic BestFreeStreaming.org directory (auto-refreshed, top-to-bottom order)
// ---------------------------------------------------------------------------
interface BestFreeStreamingSite {
  id: string;
  name: string;
  url: string;
  base: string;
}

interface BfsCacheEntry {
  updatedAt: number;
  sites: BestFreeStreamingSite[];
}

const BFS_BASE = 'https://www.bestfreestreaming.org';
const BFS_CACHE_TTL_MS = 15 * 60 * 1000;
const BFS_CACHE = new Map<string, BfsCacheEntry>();
const BFS_ALLOWED_HOSTS = new Set<string>(
  EXTRACT_SITE_REGISTRY.map((s) => {
    try {
      return new URL(s.base).hostname.replace(/^www\./, '').toLowerCase();
    } catch {
      return '';
    }
  }).filter(Boolean)
);

const BFS_IGNORE_HOST_RE =
  /bestfreestreaming\.|jsdelivr\.|adblock|ublock|duckduckgo|brave\.com|play\.google\.|google\.com|sucuri\.|virustotal\.|themarkup\.|httpstatus\.|similarweb\.|whois\.|cloudflare\.|reddit\.|github\.|twitter\.|x\.com|discord\.|t\.me|youtube\.|facebook\.|instagram\.|wikipedia\.|scamadviser\.|urlvoid\.|mozilla\.|apple\.com|microsoft\.com|fonts\.g|gstatic\./i;

function prettyHostName(hostname: string): string {
  const clean = hostname.replace(/^www\./, '');
  const parts = clean.split('.');
  const main = parts.length >= 2 ? parts[parts.length - 2] : parts[0];
  if (!main) return clean;
  return main.charAt(0).toUpperCase() + main.slice(1);
}

function parseBestFreeStreamingHtml(html: string): BestFreeStreamingSite[] {
  const seen = new Set<string>();
  const sites: BestFreeStreamingSite[] = [];
  const regex = /href\s*=\s*(?:"(https?:\/\/[^"#]+)"|'(https?:\/\/[^'#]+)')/gi;
  let m: RegExpExecArray | null;
  while ((m = regex.exec(html)) !== null) {
    const raw = decodeHtmlEntities((m[1] || m[2] || '').trim());
    if (!raw || !isHttpUrl(raw) || isDisallowedMetadataHost(raw)) continue;
    try {
      const u = new URL(raw);
      const host = u.hostname.replace(/^www\./, '').toLowerCase();
      if (!host || !host.includes('.') || BFS_IGNORE_HOST_RE.test(host)) continue;
      if (seen.has(host)) continue;
      seen.add(host);
      BFS_ALLOWED_HOSTS.add(host);
      const pathClean = u.pathname && u.pathname !== '/' ? u.pathname : '';
      sites.push({
        id: host.replace(/[^a-z0-9]+/g, '-'),
        name: prettyHostName(host),
        url: `${u.origin}${pathClean}`,
        base: u.origin,
      });
    } catch {
      // ignore invalid URL
    }
  }
  return sites;
}

async function fetchBestFreeStreamingDirectory(
  type: string,
  forceRefresh = false
): Promise<{
  category: string;
  updatedAt: number;
  sites: BestFreeStreamingSite[];
  fromFallback: boolean;
}> {
  const category = type === 'anime' ? 'anime' : type === 'series' ? 'tv-shows' : 'movies';
  const cached = BFS_CACHE.get(category);
  if (
    !forceRefresh &&
    cached &&
    Date.now() - cached.updatedAt < BFS_CACHE_TTL_MS &&
    cached.sites.length > 0
  ) {
    return { category, updatedAt: cached.updatedAt, sites: cached.sites, fromFallback: false };
  }

  try {
    const r = await fetchWithTimeout(
      `${BFS_BASE}/sites/${category}`,
      {
        headers: {
          Accept: 'text/html,application/xhtml+xml,*/*',
          Referer: `${BFS_BASE}/`,
        },
      },
      9000
    );
    if (r.ok) {
      const html = (await r.text()).slice(0, 600000);
      const parsed = parseBestFreeStreamingHtml(html);
      if (parsed.length > 0) {
        const entry: BfsCacheEntry = { updatedAt: Date.now(), sites: parsed };
        BFS_CACHE.set(category, entry);
        return { category, updatedAt: entry.updatedAt, sites: parsed, fromFallback: false };
      }
    }
  } catch {
    // fall through to cached / fallback list
  }

  if (cached && cached.sites.length > 0) {
    return { category, updatedAt: cached.updatedAt, sites: cached.sites, fromFallback: true };
  }

  const fallback = EXTRACT_SITE_REGISTRY.filter((s) =>
    type === 'anime'
      ? s.category === 'anime' || s.category === 'both'
      : s.category === 'movie_series' || s.category === 'both'
  ).map((s) => ({
    id: s.id,
    name: s.name,
    url: s.base,
    base: s.base,
  }));
  return { category, updatedAt: Date.now(), sites: fallback, fromFallback: true };
}

function isAllowedDynamicSiteUrl(rawUrl: string): boolean {
  if (!isHttpUrl(rawUrl) || isDisallowedMetadataHost(rawUrl)) return false;
  try {
    const host = new URL(rawUrl).hostname.replace(/^www\./, '').toLowerCase();
    return BFS_ALLOWED_HOSTS.has(host);
  } catch {
    return false;
  }
}

async function scrapeGenericSite(
  site: { id: string; name: string; base: string },
  opts: {
    title: string;
    type: string;
    tmdbId?: number;
    anilistId?: number;
    malId?: number;
    season: number;
    episode: number;
  }
): Promise<ExtractedStreamItem[]> {
  const candidateUrls: string[] = [];
  const encodedTitle = encodeURIComponent(opts.title);
  const titleTokens = normalizeTitle(opts.title)
    .split(/\s+/)
    .filter((t) => t.length >= 3);

  if (opts.type === 'anime') {
    if (opts.anilistId) {
      candidateUrls.push(
        `${site.base}/embed?type=anime&id=${opts.anilistId}&episode=${opts.episode}`
      );
      candidateUrls.push(`${site.base}/watch/${opts.anilistId}/${opts.episode}`);
      candidateUrls.push(`${site.base}/anime/${opts.anilistId}`);
    }
    if (opts.malId) {
      candidateUrls.push(`${site.base}/stream/mal/${opts.malId}/${opts.episode}/sub`);
    }
    candidateUrls.push(`${site.base}/search?q=${encodedTitle}`);
    candidateUrls.push(`${site.base}/filter?keyword=${encodedTitle}`);
    candidateUrls.push(`${site.base}/?s=${encodedTitle}`);
  } else {
    if (opts.tmdbId) {
      if (opts.type === 'movie') {
        candidateUrls.push(`${site.base}/embed/movie/${opts.tmdbId}`);
        candidateUrls.push(`${site.base}/watch/movie/${opts.tmdbId}`);
        candidateUrls.push(`${site.base}/movie/${opts.tmdbId}`);
      } else {
        candidateUrls.push(`${site.base}/embed/tv/${opts.tmdbId}/${opts.season}/${opts.episode}`);
        candidateUrls.push(`${site.base}/watch/tv/${opts.tmdbId}/${opts.season}/${opts.episode}`);
        candidateUrls.push(`${site.base}/tv/${opts.tmdbId}/${opts.season}/${opts.episode}`);
      }
    }
    candidateUrls.push(`${site.base}/search?q=${encodedTitle}`);
    candidateUrls.push(`${site.base}/search/${encodedTitle}`);
  }

  for (const url of candidateUrls.slice(0, 4)) {
    if (!isHttpUrl(url) || isDisallowedMetadataHost(url)) continue;
    try {
      const r = await fetchWithTimeout(
        url,
        { headers: { Referer: `${site.base}/`, Accept: 'text/html,application/json,*/*' } },
        4500
      );
      if (!r.ok) continue;
      const html = (await r.text()).slice(0, 280000);
      const finalUrl = r.url || url;

      // 1. Direct .m3u8 / .mp4 extraction from page source or inline JSON
      const direct = extractDirectUrlsFromText(html, finalUrl, site.name);
      if (direct.length > 0) return direct;

      // 2. Follow first matching watch/movie/tv/anime link from search pages
      if (
        finalUrl.includes('search') ||
        finalUrl.includes('keyword=') ||
        finalUrl.includes('?s=')
      ) {
        const hrefRe = /href\s*=\s*(?:"([^"]+)"|'([^']+)')/gi;
        let hm: RegExpExecArray | null;
        let matchedWatchUrl: string | null = null;
        while ((hm = hrefRe.exec(html)) !== null) {
          const rawHref = decodeHtmlEntities((hm[1] || hm[2] || '').trim());
          if (!rawHref || rawHref.startsWith('#') || rawHref.startsWith('javascript:')) continue;
          if (!/\/(watch|movie|movies|tv|series|anime|episode|embed)\//i.test(rawHref)) continue;
          const lowerHref = rawHref.toLowerCase();
          const tokenHit =
            titleTokens.length === 0 || titleTokens.some((tok) => lowerHref.includes(tok));
          if (!tokenHit) continue;
          try {
            const abs = new URL(rawHref, finalUrl).toString();
            if (isHttpUrl(abs) && !isDisallowedMetadataHost(abs)) {
              matchedWatchUrl = abs;
              break;
            }
          } catch {
            // ignore bad href
          }
        }
        if (matchedWatchUrl) {
          try {
            const wRes = await fetchWithTimeout(
              matchedWatchUrl,
              { headers: { Referer: finalUrl, Accept: 'text/html,*/*' } },
              4500
            );
            if (wRes.ok) {
              const wHtml = (await wRes.text()).slice(0, 260000);
              const wDirect = extractDirectUrlsFromText(
                wHtml,
                wRes.url || matchedWatchUrl,
                site.name
              );
              if (wDirect.length > 0) return wDirect;
              const wIframe = wHtml.match(/<iframe[^>]+src\s*=\s*(?:"([^"]+)"|'([^']+)')/i);
              const wRawSrc = wIframe
                ? decodeHtmlEntities(wIframe[1] || wIframe[2] || '').trim()
                : '';
              if (wRawSrc && !wRawSrc.startsWith('data:') && !wRawSrc.startsWith('about:')) {
                const absIframe = new URL(wRawSrc, wRes.url || matchedWatchUrl).toString();
                if (isHttpUrl(absIframe) && !isDisallowedMetadataHost(absIframe)) {
                  return [
                    {
                      id: `${site.id}-search-iframe`,
                      provider: site.name,
                      label: `${site.name} · Clean embed`,
                      url: absIframe,
                      kind: 'embed',
                      referer: wRes.url || matchedWatchUrl,
                      score: 54,
                    },
                  ];
                }
              }
            }
          } catch {
            // ignore watch page failure
          }
        }
      }

      // 3. Check for a clean embedded player iframe on watch/embed pages
      if (
        url.includes('/embed') ||
        url.includes('/watch') ||
        url.includes('/movie/') ||
        url.includes('/tv/')
      ) {
        const iframeMatch = html.match(/<iframe[^>]+src\s*=\s*(?:"([^"]+)"|'([^']+)')/i);
        const rawSrc = iframeMatch
          ? decodeHtmlEntities(iframeMatch[1] || iframeMatch[2] || '').trim()
          : '';
        if (rawSrc && !rawSrc.startsWith('data:') && !rawSrc.startsWith('about:')) {
          try {
            const abs = new URL(rawSrc, finalUrl).toString();
            if (isHttpUrl(abs) && !isDisallowedMetadataHost(abs)) {
              return [
                {
                  id: `${site.id}-iframe`,
                  provider: site.name,
                  label: `${site.name} · Clean embed`,
                  url: abs,
                  kind: 'embed',
                  referer: finalUrl,
                  score: 52,
                },
              ];
            }
          } catch {
            // ignore bad iframe url
          }
        }
      }
    } catch {
      // try next URL pattern
    }
  }
  return [];
}

// Fetch live ordered directory from https://www.bestfreestreaming.org/
app.get('/api/sources/bestfreestreaming', async (req: Request, res: Response) => {
  const type = typeof req.query.type === 'string' ? req.query.type : 'movie';
  const refresh = req.query.refresh === '1' || req.query.refresh === 'true';
  try {
    const dir = await fetchBestFreeStreamingDirectory(type, refresh);
    res.json({
      source: `${BFS_BASE}/sites/${dir.category}`,
      category: dir.category,
      updatedAt: dir.updatedAt,
      fromFallback: dir.fromFallback,
      count: dir.sites.length,
      sites: dir.sites,
    });
  } catch (err) {
    res.status(502).json({
      error: err instanceof Error ? err.message : 'Failed to load BestFreeStreaming directory.',
    });
  }
});

// Scrape a single allowlisted site from BestFreeStreaming.org (for live sequential client progress)
app.post('/api/sources/extract-site', async (req: Request, res: Response) => {
  const siteUrl = String(req.body?.siteUrl || '').trim();
  const siteName = String(req.body?.siteName || '').trim() || 'Mirror';
  const title = String(req.body?.title || '').trim();
  const year = typeof req.body?.year === 'number' ? req.body.year : undefined;
  const type = typeof req.body?.type === 'string' ? req.body.type : 'movie';
  const tmdbId = typeof req.body?.tmdbId === 'number' ? req.body.tmdbId : undefined;
  const anilistId = typeof req.body?.anilistId === 'number' ? req.body.anilistId : undefined;
  const malId = typeof req.body?.malId === 'number' ? req.body.malId : undefined;
  const season = typeof req.body?.season === 'number' ? req.body.season : 1;
  const episode = typeof req.body?.episode === 'number' ? req.body.episode : 1;

  if (!title || !siteUrl) {
    res.status(400).json({ error: 'Missing title or siteUrl.' });
    return;
  }

  // Ensure the directory cache is warm so freshly discovered hosts are in the allowlist
  if (!isAllowedDynamicSiteUrl(siteUrl)) {
    await fetchBestFreeStreamingDirectory(type, false);
  }
  if (!isAllowedDynamicSiteUrl(siteUrl)) {
    res
      .status(403)
      .json({ error: 'Site URL is not in the BestFreeStreaming directory allowlist.' });
    return;
  }

  try {
    const parsed = new URL(siteUrl);
    const base = parsed.origin;
    const hostId = parsed.hostname.replace(/^www\./, '').replace(/[^a-z0-9]+/g, '-');
    let found: ExtractedStreamItem[] = [];
    if (hostId.includes('moviebox')) {
      found = await scrapeMovieBox(title, year, type, season, episode);
    } else {
      found = await scrapeGenericSite(
        { id: hostId, name: siteName, base },
        { title, type, tmdbId, anilistId, malId, season, episode }
      );
    }
    res.json({
      site: { id: hostId, name: siteName, url: siteUrl, base },
      streams: found.sort((a, b) => b.score - a.score).slice(0, 12),
    });
  } catch (err) {
    res.json({
      site: { name: siteName, url: siteUrl },
      streams: [],
      error: err instanceof Error ? err.message : 'Scrape failed.',
    });
  }
});

app.post('/api/sources/extract', async (req: Request, res: Response) => {
  const title = String(req.body?.title || '').trim();
  const year = typeof req.body?.year === 'number' ? req.body.year : undefined;
  const type = typeof req.body?.type === 'string' ? req.body.type : 'movie';
  const mode = typeof req.body?.mode === 'string' ? req.body.mode : 'bestfreestreaming';
  const startIndex =
    typeof req.body?.startIndex === 'number' && req.body.startIndex >= 0 ? req.body.startIndex : 0;
  const maxSites =
    typeof req.body?.maxSites === 'number' ? Math.min(20, Math.max(1, req.body.maxSites)) : 12;
  const tmdbId = typeof req.body?.tmdbId === 'number' ? req.body.tmdbId : undefined;
  const anilistId = typeof req.body?.anilistId === 'number' ? req.body.anilistId : undefined;
  const malId = typeof req.body?.malId === 'number' ? req.body.malId : undefined;
  const season = typeof req.body?.season === 'number' ? req.body.season : 1;
  const episode = typeof req.body?.episode === 'number' ? req.body.episode : 1;
  const requestedSiteIds = Array.isArray(req.body?.siteIds)
    ? req.body.siteIds.filter(
        (s: unknown): s is string => typeof s === 'string' && s.trim().length > 0
      )
    : [];

  if (!title) {
    res.status(400).json({ error: 'Missing media title.' });
    return;
  }

  // Sequential top-to-bottom BestFreeStreaming.org mode
  if (mode === 'bestfreestreaming' && requestedSiteIds.length === 0) {
    const dir = await fetchBestFreeStreamingDirectory(type, Boolean(req.body?.refresh));
    const slice = dir.sites.slice(startIndex, startIndex + maxSites);
    const checkedProviders: string[] = [];
    const attempts: Array<{ name: string; url: string; found: number; direct: boolean }> = [];
    const streams: ExtractedStreamItem[] = [];

    for (const site of slice) {
      checkedProviders.push(site.name);
      try {
        const found = await scrapeGenericSite(site, {
          title,
          type,
          tmdbId,
          anilistId,
          malId,
          season,
          episode,
        });
        const hasDirect = found.some((s) => s.kind !== 'embed');
        attempts.push({ name: site.name, url: site.url, found: found.length, direct: hasDirect });
        if (found.length > 0) {
          streams.push(...found);
          // Stop as soon as a direct playable HLS/MP4 stream is discovered
          if (hasDirect) break;
        }
      } catch {
        attempts.push({ name: site.name, url: site.url, found: 0, direct: false });
      }
    }

    const dedup = new Map<string, ExtractedStreamItem>();
    for (const s of streams) {
      if (!dedup.has(s.url) || s.score > (dedup.get(s.url)?.score ?? 0)) dedup.set(s.url, s);
    }

    res.json({
      streams: Array.from(dedup.values())
        .sort((a, b) => b.score - a.score)
        .slice(0, 24),
      checkedProviders,
      attempts,
      totalSites: dir.sites.length,
      nextIndex: startIndex + checkedProviders.length,
      directoryUpdatedAt: dir.updatedAt,
      notes: dir.fromFallback ? ['Using cached/fallback mirror list.'] : [],
    });
    return;
  }

  let selectedSites = EXTRACT_SITE_REGISTRY.filter((s) =>
    requestedSiteIds.length > 0
      ? requestedSiteIds.includes(s.id)
      : type === 'anime'
        ? s.category === 'anime' || s.category === 'both'
        : s.category === 'movie_series' || s.category === 'both'
  ).slice(0, 10);

  const checkedProviders = selectedSites.map((s) => s.name);
  const streams: ExtractedStreamItem[] = [];
  const tasks: Array<Promise<ExtractedStreamItem[]>> = selectedSites.map((site) => {
    if (site.id === 'moviebox') {
      return scrapeMovieBox(title, year, type, season, episode);
    }
    return scrapeGenericSite(site, {
      title,
      type,
      tmdbId,
      anilistId,
      malId,
      season,
      episode,
    });
  });

  const settled = await Promise.allSettled(tasks);
  for (const s of settled) {
    if (s.status === 'fulfilled') streams.push(...s.value);
  }

  const dedup = new Map<string, ExtractedStreamItem>();
  for (const s of streams) {
    if (!dedup.has(s.url) || s.score > (dedup.get(s.url)?.score ?? 0)) dedup.set(s.url, s);
  }

  res.json({
    streams: Array.from(dedup.values())
      .sort((a, b) => b.score - a.score)
      .slice(0, 24),
    checkedProviders,
    notes: [],
  });
});

// ---------------------------------------------------------------------------
// Torrent Search & Zero-Wait Sequential WebTorrent Streaming Engine
// ---------------------------------------------------------------------------
const TORRENT_TMP_DIR = path.join(os.tmpdir(), 'anisere-torrents');
const MAX_ACTIVE_TORRENTS = 3;
const TORRENT_IDLE_MS = 15 * 60 * 1000;

const TORRENT_TRACKERS = [
  'udp://tracker.opentrackr.org:1337/announce',
  'udp://open.stealth.si:80/announce',
  'udp://tracker.torrent.eu.org:451/announce',
  'udp://exodus.desync.com:6969/announce',
  'udp://tracker.tiny-vps.com:6969/announce',
  'udp://movies.zsw.ca:6969/announce',
  'wss://tracker.openwebtorrent.com',
  'wss://tracker.btorrent.xyz',
];

interface TorrentSearchResultItem {
  id: string;
  source: 'YTS' | 'APIBay' | 'Nyaa' | 'EZTV' | 'Torrentio';
  title: string;
  infoHash: string;
  magnet: string;
  quality?: string;
  sizeLabel: string;
  seeds: number;
  peers: number;
  season?: number;
  episode?: number;
  score: number;
}

interface WtFile {
  name: string;
  path: string;
  length: number;
  select: () => void;
  deselect: () => void;
  createReadStream: (opts?: { start?: number; end?: number }) => NodeJS.ReadableStream;
}

interface WtTorrent {
  infoHash: string;
  name: string;
  ready: boolean;
  progress: number;
  downloadSpeed: number;
  numPeers: number;
  files: WtFile[];
  on: (event: string, cb: (...args: unknown[]) => void) => void;
  once: (event: string, cb: (...args: unknown[]) => void) => void;
  destroy: (opts?: { destroyStore?: boolean }, cb?: () => void) => void;
}

interface WtClient {
  add: (
    torrentId: string,
    opts?: { path?: string; announce?: string[]; destroyStoreOnDestroy?: boolean },
    cb?: (torrent: WtTorrent) => void
  ) => WtTorrent;
  get: (torrentId: string) => WtTorrent | null | undefined;
  on: (event: string, cb: (err: unknown) => void) => void;
}

interface ActiveTorrentEntry {
  infoHash: string;
  torrent: WtTorrent;
  lastUsed: number;
  readyPromise: Promise<WtTorrent>;
}

let wtClientPromise: Promise<WtClient> | null = null;
const activeTorrents = new Map<string, ActiveTorrentEntry>();

function formatBytesServer(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let idx = 0;
  let val = bytes;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx += 1;
  }
  return `${val >= 100 ? val.toFixed(0) : val.toFixed(1)} ${units[idx]}`;
}

function extractInfoHash(magnet: string): string | null {
  const m = magnet.match(/xt=urn:btih:([a-zA-Z0-9]{32,40})/i);
  return m ? m[1].toLowerCase() : null;
}

function buildMagnet(infoHash: string, name: string): string {
  const params = new URLSearchParams({
    dn: name || infoHash,
  });
  let url = `magnet:?xt=urn:btih:${encodeURIComponent(infoHash.toLowerCase())}&${params.toString()}`;
  for (const tr of TORRENT_TRACKERS) {
    url += `&tr=${encodeURIComponent(tr)}`;
  }
  return url;
}

function enhanceMagnet(rawMagnet: string): string {
  let enhanced = rawMagnet.trim();
  const lower = enhanced.toLowerCase();
  for (const tr of TORRENT_TRACKERS) {
    if (
      !lower.includes(encodeURIComponent(tr).toLowerCase()) &&
      !lower.includes(tr.toLowerCase())
    ) {
      enhanced += `&tr=${encodeURIComponent(tr)}`;
    }
  }
  return enhanced;
}

function detectQuality(text: string): string | undefined {
  const m = text.match(/\b(2160p|4k|1080p|720p|480p)\b/i);
  if (!m) return undefined;
  const val = m[1].toLowerCase();
  return val === '4k' ? '2160p' : val;
}

function mimeForVideoName(fileName: string): string {
  const lower = fileName.toLowerCase();
  if (lower.endsWith('.mp4') || lower.endsWith('.m4v')) return 'video/mp4';
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.avi')) return 'video/x-msvideo';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.ts')) return 'video/mp2t';
  if (lower.endsWith('.ogv')) return 'video/ogg';
  return 'application/octet-stream';
}

function pickBestTorrentFile(
  files: WtFile[],
  opts: { fileIndex?: number; season?: number; episode?: number }
): { file: WtFile; index: number } | null {
  if (files.length === 0) return null;
  if (
    opts.fileIndex != null &&
    Number.isInteger(opts.fileIndex) &&
    opts.fileIndex >= 0 &&
    opts.fileIndex < files.length
  ) {
    return { file: files[opts.fileIndex], index: opts.fileIndex };
  }

  const videoEntries = files
    .map((file, index) => ({ file, index }))
    .filter(({ file }) => isVideoFilename(file.name));

  if (videoEntries.length === 0) {
    let largestIdx = 0;
    for (let i = 1; i < files.length; i++) {
      if (files[i].length > files[largestIdx].length) largestIdx = i;
    }
    return { file: files[largestIdx], index: largestIdx };
  }

  if (opts.season != null || opts.episode != null) {
    const scored = videoEntries.map((entry) => {
      const se = parseSeasonEpisodeFromName(`${entry.file.path} ${entry.file.name}`);
      let score = 0;
      if (opts.season != null && se.season === opts.season) score += 40;
      if (opts.episode != null && se.episode === opts.episode) score += 70;
      if (opts.episode != null && se.episode != null && se.episode !== opts.episode) score -= 50;
      if (/\.mp4$/i.test(entry.file.name)) score += 10;
      else if (/\.webm$/i.test(entry.file.name)) score += 6;
      return { entry, score };
    });
    scored.sort((a, b) => b.score - a.score || b.entry.file.length - a.entry.file.length);
    if (scored[0].score > 0) return scored[0].entry;
  }

  // Prefer largest MP4/WebM if close in size, otherwise largest video overall
  videoEntries.sort((a, b) => {
    const aBrowser = /\.(mp4|m4v|webm)$/i.test(a.file.name) ? 1 : 0;
    const bBrowser = /\.(mp4|m4v|webm)$/i.test(b.file.name) ? 1 : 0;
    if (aBrowser !== bBrowser && Math.min(a.file.length, b.file.length) > 20 * 1024 * 1024) {
      return bBrowser - aBrowser;
    }
    return b.file.length - a.file.length;
  });
  return videoEntries[0];
}

async function getWebTorrentClient(): Promise<WtClient> {
  if (!wtClientPromise) {
    wtClientPromise = (async () => {
      await fs.mkdir(TORRENT_TMP_DIR, { recursive: true });
      const mod = await import('webtorrent');
      const WebTorrentCtor = (mod.default ?? mod) as unknown as new (
        opts?: Record<string, unknown>
      ) => WtClient;
      const client = new WebTorrentCtor({
        maxConns: 65,
        dht: true,
        tracker: true,
        lsd: false,
      });
      client.on('error', (err) => {
        console.warn(
          '[WebTorrent] client warning:',
          err instanceof Error ? err.message : String(err)
        );
      });
      return client;
    })();
  }
  return wtClientPromise;
}

function evictTorrent(infoHash: string) {
  const entry = activeTorrents.get(infoHash);
  if (!entry) return;
  activeTorrents.delete(infoHash);
  try {
    entry.torrent.destroy({ destroyStore: true }, () => {
      fs.rm(path.join(TORRENT_TMP_DIR, infoHash), { recursive: true, force: true }).catch(() => {});
    });
  } catch {
    // ignore destroy errors
  }
}

setInterval(
  () => {
    const now = Date.now();
    for (const [hash, entry] of activeTorrents.entries()) {
      if (now - entry.lastUsed > TORRENT_IDLE_MS) {
        evictTorrent(hash);
      }
    }
  },
  2 * 60 * 1000
).unref();

async function ensureTorrentReady(rawMagnet: string): Promise<WtTorrent> {
  const infoHash = extractInfoHash(rawMagnet);
  if (!infoHash) {
    throw new Error('Magnet link is missing a valid btih info hash.');
  }

  const existing = activeTorrents.get(infoHash);
  if (existing) {
    existing.lastUsed = Date.now();
    return existing.readyPromise;
  }

  // Keep active torrent count bounded
  if (activeTorrents.size >= MAX_ACTIVE_TORRENTS) {
    let oldestHash = '';
    let oldestTime = Infinity;
    for (const [hash, entry] of activeTorrents.entries()) {
      if (entry.lastUsed < oldestTime) {
        oldestTime = entry.lastUsed;
        oldestHash = hash;
      }
    }
    if (oldestHash) evictTorrent(oldestHash);
  }

  const client = await getWebTorrentClient();
  const magnet = enhanceMagnet(rawMagnet);
  const storePath = path.join(TORRENT_TMP_DIR, infoHash);
  await fs.mkdir(storePath, { recursive: true });

  const alreadyInClient = client.get(infoHash);
  const torrent =
    alreadyInClient ||
    client.add(magnet, {
      path: storePath,
      announce: TORRENT_TRACKERS,
      destroyStoreOnDestroy: true,
    });

  torrent.on('error', (err) => {
    console.warn(
      `[WebTorrent] ${infoHash} error:`,
      err instanceof Error ? err.message : String(err)
    );
  });

  const readyPromise = new Promise<WtTorrent>((resolve, reject) => {
    if (torrent.ready) {
      resolve(torrent);
      return;
    }
    const timer = setTimeout(() => {
      reject(
        new Error(
          'Timed out waiting for torrent metadata/peers (22s). Try a result with more seeds.'
        )
      );
    }, 22000);
    torrent.once('ready', () => {
      clearTimeout(timer);
      resolve(torrent);
    });
    torrent.once('error', (err) => {
      clearTimeout(timer);
      reject(err instanceof Error ? err : new Error('Torrent failed to initialize.'));
    });
  });

  activeTorrents.set(infoHash, {
    infoHash,
    torrent,
    lastUsed: Date.now(),
    readyPromise,
  });

  try {
    return await readyPromise;
  } catch (err) {
    evictTorrent(infoHash);
    throw err;
  }
}

async function searchYtsTorrents(title: string, year?: number): Promise<TorrentSearchResultItem[]> {
  const query = year ? `${title}` : title;
  try {
    const res = await fetchWithTimeout(
      `https://yts.mx/api/v2/list_movies.json?query_term=${encodeURIComponent(query)}&limit=10&sort_by=seeds`,
      { headers: { Accept: 'application/json' } },
      6500
    );
    if (!res.ok) return [];
    const json = (await res.json()) as {
      data?: {
        movies?: Array<{
          title?: string;
          year?: number;
          torrents?: Array<{
            hash?: string;
            quality?: string;
            type?: string;
            size?: string;
            seeds?: number;
            peers?: number;
          }>;
        }>;
      };
    };
    const out: TorrentSearchResultItem[] = [];
    for (const movie of json.data?.movies || []) {
      const mTitle = movie.title || title;
      for (const t of movie.torrents || []) {
        if (!t.hash) continue;
        const label = `${mTitle} ${movie.year || ''} ${t.quality || ''} ${t.type || ''}`.trim();
        out.push({
          id: `yts-${t.hash.toLowerCase()}`,
          source: 'YTS',
          title: label,
          infoHash: t.hash.toLowerCase(),
          magnet: buildMagnet(t.hash, label),
          quality: t.quality,
          sizeLabel: t.size || '—',
          seeds: Number(t.seeds || 0),
          peers: Number(t.peers || 0),
          score: 0,
        });
      }
    }
    return out;
  } catch {
    return [];
  }
}

async function searchApiBayTorrents(
  query: string,
  mediaType: string
): Promise<TorrentSearchResultItem[]> {
  const cat = mediaType === 'movie' ? '200' : mediaType === 'series' ? '205' : '0';
  try {
    const res = await fetchWithTimeout(
      `https://apibay.org/q.php?q=${encodeURIComponent(query)}&cat=${cat}`,
      { headers: { Accept: 'application/json' } },
      6500
    );
    if (!res.ok) return [];
    const items = (await res.json()) as Array<{
      id?: string;
      name?: string;
      info_hash?: string;
      size?: string;
      seeders?: string;
      leechers?: string;
    }>;
    if (!Array.isArray(items)) return [];
    const out: TorrentSearchResultItem[] = [];
    for (const item of items) {
      const hash = (item.info_hash || '').toLowerCase();
      if (!hash || hash === '0000000000000000000000000000000000000000') continue;
      const name = (item.name || '').trim();
      if (!name || name === 'No results returned') continue;
      const se = parseSeasonEpisodeFromName(name);
      out.push({
        id: `apibay-${hash}`,
        source: 'APIBay',
        title: name,
        infoHash: hash,
        magnet: buildMagnet(hash, name),
        quality: detectQuality(name),
        sizeLabel: formatBytesServer(Number(item.size || 0)),
        seeds: Number(item.seeders || 0),
        peers: Number(item.leechers || 0),
        season: se.season,
        episode: se.episode,
        score: 0,
      });
    }
    return out;
  } catch {
    return [];
  }
}

async function searchNyaaTorrents(query: string): Promise<TorrentSearchResultItem[]> {
  try {
    const res = await fetchWithTimeout(
      `https://nyaa.si/?page=rss&q=${encodeURIComponent(query)}&c=1_2&s=seeders&o=desc`,
      { headers: { Accept: 'application/rss+xml, application/xml, text/xml' } },
      6500
    );
    if (!res.ok) return [];
    const xml = await res.text();
    const out: TorrentSearchResultItem[] = [];
    const itemRe = /<item>([\s\S]*?)<\/item>/gi;
    let m: RegExpExecArray | null;
    while ((m = itemRe.exec(xml)) !== null && out.length < 25) {
      const block = m[1];
      const tag = (name: string) => {
        const re = new RegExp(`<${name}>([\\s\\S]*?)<\\/${name}>`, 'i');
        const hit = block.match(re);
        return hit ? decodeHtmlEntities(hit[1].replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')) : '';
      };
      const title = tag('title');
      const infoHash = tag('nyaa:infoHash').toLowerCase();
      if (!title || !infoHash) continue;
      const se = parseSeasonEpisodeFromName(title);
      out.push({
        id: `nyaa-${infoHash}`,
        source: 'Nyaa',
        title,
        infoHash,
        magnet: buildMagnet(infoHash, title),
        quality: detectQuality(title),
        sizeLabel: tag('nyaa:size') || '—',
        seeds: Number(tag('nyaa:seeders') || 0),
        peers: Number(tag('nyaa:leechers') || 0),
        season: se.season,
        episode: se.episode,
        score: 0,
      });
    }
    return out;
  } catch {
    return [];
  }
}

app.post('/api/torrent/search', async (req: Request, res: Response) => {
  const title = String(req.body?.title || '').trim();
  const altTitles = Array.isArray(req.body?.altTitles)
    ? req.body.altTitles.filter(
        (t: unknown): t is string => typeof t === 'string' && t.trim().length > 0
      )
    : [];
  const year = typeof req.body?.year === 'number' ? req.body.year : undefined;
  const mediaType = typeof req.body?.type === 'string' ? req.body.type : 'movie';
  const season = typeof req.body?.season === 'number' ? req.body.season : undefined;
  const episode = typeof req.body?.episode === 'number' ? req.body.episode : undefined;

  if (!title) {
    res.status(400).json({ error: 'Missing media title.' });
    return;
  }

  const epTag =
    season != null && episode != null
      ? `S${String(season).padStart(2, '0')}E${String(episode).padStart(2, '0')}`
      : episode != null
        ? String(episode).padStart(2, '0')
        : '';

  const tasks: Array<Promise<TorrentSearchResultItem[]>> = [];
  if (mediaType === 'movie') {
    tasks.push(searchYtsTorrents(title, year));
    tasks.push(searchApiBayTorrents(year ? `${title} ${year}` : title, 'movie'));
  } else if (mediaType === 'anime') {
    tasks.push(searchNyaaTorrents(epTag ? `${title} ${epTag}` : title));
    if (altTitles[0] && altTitles[0].toLowerCase() !== title.toLowerCase()) {
      tasks.push(searchNyaaTorrents(epTag ? `${altTitles[0]} ${epTag}` : altTitles[0]));
    }
    tasks.push(searchApiBayTorrents(epTag ? `${title} ${epTag}` : title, 'anime'));
  } else {
    tasks.push(searchApiBayTorrents(epTag ? `${title} ${epTag}` : title, 'series'));
    if (epTag) {
      tasks.push(searchApiBayTorrents(title, 'series'));
    }
  }

  const settled = await Promise.allSettled(tasks);
  const allTitles = [title, ...altTitles].filter(Boolean);
  const tokens = buildTitleTokens(allTitles);
  const dedup = new Map<string, TorrentSearchResultItem>();

  for (const s of settled) {
    if (s.status !== 'fulfilled') continue;
    for (const item of s.value) {
      const base = scoreVideoMatch(
        item.title,
        item.title,
        allTitles,
        tokens,
        year,
        season,
        episode
      );
      const seedBoost = Math.min(45, Math.round(Math.log10(Math.max(1, item.seeds + 1)) * 18));
      const mp4Boost = /mp4|x264|h\.?264|web-?dl|webrip/i.test(item.title) ? 8 : 0;
      const qualityBoost =
        item.quality === '1080p'
          ? 10
          : item.quality === '720p'
            ? 7
            : item.quality === '2160p'
              ? 5
              : 0;
      const totalScore = base.score + seedBoost + mp4Boost + qualityBoost;
      if (base.score < 20 && item.seeds < 2) continue;

      const candidate: TorrentSearchResultItem = {
        ...item,
        season: item.season ?? base.season,
        episode: item.episode ?? base.episode,
        score: totalScore,
      };
      const prev = dedup.get(item.infoHash);
      if (!prev || candidate.score > prev.score || candidate.seeds > prev.seeds) {
        dedup.set(item.infoHash, candidate);
      }
    }
  }

  const results = Array.from(dedup.values())
    .sort((a, b) => b.score - a.score || b.seeds - a.seeds)
    .slice(0, 25);

  res.json({ results });
});

app.get('/api/torrent/status', (req: Request, res: Response) => {
  const hash = String(req.query.hash || '')
    .trim()
    .toLowerCase();
  if (!hash || !/^[a-z0-9]{32,40}$/i.test(hash)) {
    res.json({ ready: false, progress: 0, downloadSpeed: 0, numPeers: 0 });
    return;
  }
  const entry = activeTorrents.get(hash);
  if (!entry) {
    res.json({ ready: false, progress: 0, downloadSpeed: 0, numPeers: 0 });
    return;
  }
  entry.lastUsed = Date.now();
  const t = entry.torrent;
  const files = t.ready
    ? t.files.map((f, index) => ({
        index,
        name: f.name,
        size: f.length,
        isVideo: isVideoFilename(f.name),
      }))
    : [];
  const primary = t.ready ? pickBestTorrentFile(t.files, {}) : null;

  res.json({
    ready: t.ready,
    name: t.name || undefined,
    progress: Number.isFinite(t.progress) ? t.progress : 0,
    downloadSpeed: Number.isFinite(t.downloadSpeed) ? t.downloadSpeed : 0,
    numPeers: Number.isFinite(t.numPeers) ? t.numPeers : 0,
    fileName: primary?.file.name,
    fileSize: primary?.file.length,
    files,
  });
});

app.get('/api/torrent/stream', async (req: Request, res: Response) => {
  const magnet = String(req.query.magnet || '').trim();
  if (!magnet.toLowerCase().startsWith('magnet:?') || !extractInfoHash(magnet)) {
    res.status(400).json({ error: 'Provide a valid magnet:? link with btih info hash.' });
    return;
  }

  const seasonRaw = req.query.season != null ? Number(req.query.season) : undefined;
  const episodeRaw = req.query.episode != null ? Number(req.query.episode) : undefined;
  const fileIndexRaw = req.query.fileIndex != null ? Number(req.query.fileIndex) : undefined;
  const season = seasonRaw != null && Number.isFinite(seasonRaw) ? seasonRaw : undefined;
  const episode = episodeRaw != null && Number.isFinite(episodeRaw) ? episodeRaw : undefined;
  const fileIndex =
    fileIndexRaw != null && Number.isInteger(fileIndexRaw) ? fileIndexRaw : undefined;

  let clientClosed = false;
  req.on('close', () => {
    clientClosed = true;
  });

  try {
    const torrent = await ensureTorrentReady(magnet);
    if (clientClosed) return;

    const picked = pickBestTorrentFile(torrent.files, { fileIndex, season, episode });
    if (!picked) {
      res.status(404).json({ error: 'No playable file found inside this torrent.' });
      return;
    }

    // Focus peer bandwidth strictly on the playing file for instant bufferless playback
    for (let i = 0; i < torrent.files.length; i++) {
      if (i === picked.index) torrent.files[i].select();
      else torrent.files[i].deselect();
    }

    const { file } = picked;
    const fileSize = file.length;
    const contentType = mimeForVideoName(file.name);
    const rangeHeader = req.headers.range;

    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Accept-Ranges', 'bytes');
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'no-store');
    if (req.query.download === '1') {
      const safeName = file.name.replace(/["\\\r\n]/g, '_');
      res.setHeader('Content-Disposition', `attachment; filename="${safeName}"`);
    }

    let start = 0;
    let end = Math.max(0, fileSize - 1);
    let status = 200;

    if (typeof rangeHeader === 'string' && rangeHeader.startsWith('bytes=')) {
      const parts = rangeHeader.replace(/bytes=/, '').split('-');
      const parsedStart = Number.parseInt(parts[0] || '', 10);
      const parsedEnd = parts[1] ? Number.parseInt(parts[1], 10) : fileSize - 1;
      start =
        Number.isFinite(parsedStart) && parsedStart >= 0
          ? Math.min(parsedStart, Math.max(0, fileSize - 1))
          : 0;
      end =
        Number.isFinite(parsedEnd) && parsedEnd >= start
          ? Math.min(parsedEnd, Math.max(0, fileSize - 1))
          : Math.max(0, fileSize - 1);
      status = 206;
      res.setHeader('Content-Range', `bytes ${start}-${end}/${fileSize}`);
    }

    const chunkSize = Math.max(0, end - start + 1);
    res.setHeader('Content-Length', String(chunkSize));
    res.status(status);

    if (req.method === 'HEAD' || fileSize === 0) {
      res.end();
      return;
    }

    const stream = file.createReadStream({ start, end });
    const destroyStream = () => {
      const s = stream as unknown as { destroy?: () => void };
      if (typeof s.destroy === 'function') {
        s.destroy();
      }
    };
    stream.on('error', () => {
      if (!res.headersSent) res.status(502).end();
      else res.end();
    });
    req.on('close', destroyStream);
    res.on('close', destroyStream);

    const hash = extractInfoHash(magnet);
    if (hash && activeTorrents.has(hash)) {
      activeTorrents.get(hash)!.lastUsed = Date.now();
    }

    stream.pipe(res);
  } catch (err) {
    if (clientClosed) return;
    const message = err instanceof Error ? err.message : 'Torrent streaming failed.';
    if (!res.headersSent) {
      res.status(message.includes('Timed out') ? 504 : 502).json({ error: message });
    } else {
      res.end();
    }
  }
});

// Mount Vite dev middleware in development, static dist in production
async function startServer() {
  if (!IS_PROD) {
    const { createServer: createViteServer } = await import('vite');
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: 'spa',
    });
    app.use(vite.middlewares);
  } else {
    const candidateDist = process.env.ANISERE_DIST_DIR
      ? path.resolve(process.env.ANISERE_DIST_DIR)
      : path.resolve(__dirname, 'dist');
    const distDir = fs.existsSync(candidateDist)
      ? candidateDist
      : path.resolve(__dirname, '..', 'dist');
    app.use(express.static(distDir));
    app.get('/{*splat}', (_req: Request, res: Response) => {
      res.sendFile(path.join(distDir, 'index.html'));
    });
  }

  app.listen(PORT, HOST, () => {
    console.log(`AniSere server listening at http://${HOST}:${PORT}`);
  });
}

startServer().catch((err) => {
  console.error('Failed to start AniSere server:', err);
  process.exit(1);
});
