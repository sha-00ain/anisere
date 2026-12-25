import type { LiveChannel, LiveSourceDef } from '../types/models';

export function cleanChannelName(name: string): string {
  return name
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/(\s*\(\d+\))+$/g, '')
    .trim();
}

export function cleanCategory(raw: string, fallback = 'Other'): string {
  const cleaned = raw.replace(/^[^A-Za-z0-9\u0980-\u09FF]+/, '').trim();
  if (!cleaned || cleaned.toLowerCase() === 'all') return fallback;
  if (cleaned.toUpperCase() === 'REQUEST') return 'Requested';
  if (cleaned.toUpperCase() === 'NEW CHANNEL') return 'New';
  return cleaned;
}

export function parseM3u(body: string, defaultGroup = 'Other'): LiveChannel[] {
  const lines = body.split(/\r?\n/);
  const result: LiveChannel[] = [];
  let name: string | null = null;
  let logo: string | undefined;
  let group: string | undefined;
  let headers: Record<string, string> = {};
  let lastIsOpen = false;

  const applyOption = (line: string, target: Record<string, string>) => {
    const keys: Array<[string, string]> = [
      ['#EXTVLCOPT:http-user-agent=', 'User-Agent'],
      ['#EXTVLCOPT:http-referrer=', 'Referer'],
      ['#EXTVLCOPT:http-referer=', 'Referer'],
      ['#EXTVLCOPT:http-origin=', 'Origin'],
    ];
    const lower = line.toLowerCase();
    for (const [prefix, header] of keys) {
      if (lower.startsWith(prefix.toLowerCase())) {
        target[header] = line.slice(prefix.length).trim();
        return;
      }
    }
  };

  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith('#EXTVLCOPT:')) {
      if (lastIsOpen && result.length > 0) {
        const merged = { ...result[result.length - 1].headers };
        applyOption(line, merged);
        result[result.length - 1] = { ...result[result.length - 1], headers: merged };
      } else {
        applyOption(line, headers);
      }
    } else if (line.startsWith('#EXTINF:')) {
      const comma = line.lastIndexOf(',');
      const rawName = comma >= 0 ? line.slice(comma + 1) : '';
      const tvgName = line.match(/tvg-name="([^"]*)"/)?.[1] ?? '';
      name = cleanChannelName(rawName.trim() ? rawName : tvgName);
      logo = line.match(/tvg-logo="([^"]*)"/)?.[1] || undefined;
      group = line.match(/group-title="([^"]*)"/)?.[1]?.trim() || undefined;
      headers = {};
      lastIsOpen = false;
    } else if (line.startsWith('http://') || line.startsWith('https://')) {
      if (name) {
        result.push({
          id: name.toLowerCase(),
          name,
          url: line,
          logo,
          group: group || defaultGroup,
          headers,
        });
        lastIsOpen = true;
      }
      name = null;
      logo = undefined;
      group = undefined;
      headers = {};
    } else if (!line.startsWith('#')) {
      name = null;
      lastIsOpen = false;
    }
  }
  return result;
}

export function parseLiveJson(body: string, defaultGroup = 'Other'): LiveChannel[] {
  let decoded: unknown;
  try {
    decoded = JSON.parse(body);
  } catch {
    return [];
  }
  const items = Array.isArray(decoded)
    ? decoded
    : decoded && typeof decoded === 'object' && Array.isArray((decoded as { channels?: unknown[] }).channels)
      ? (decoded as { channels: unknown[] }).channels
      : [];

  const result: LiveChannel[] = [];
  for (const item of items) {
    if (!item || typeof item !== 'object') continue;
    const obj = item as Record<string, unknown>;
    if (String(obj.visibility ?? '').toLowerCase() === 'unpublic') continue;
    const name = cleanChannelName(String(obj.name ?? ''));
    if (!name) continue;
    const group = cleanCategory(String(obj.category ?? ''), defaultGroup);
    const logoRaw = typeof obj.logo === 'string' ? obj.logo.trim() : '';
    const logo = logoRaw || undefined;
    const seen = new Set<string>();
    const servers = Array.isArray(obj.servers)
      ? obj.servers
      : obj.url
        ? [{ url: obj.url }]
        : [];
    for (const server of servers) {
      if (!server || typeof server !== 'object') continue;
      const srv = server as Record<string, unknown>;
      const url = String(srv.url ?? srv.stream_link ?? '').trim();
      if (!(url.startsWith('http://') || url.startsWith('https://')) || seen.has(url)) continue;
      seen.add(url);
      const headers: Record<string, string> = {};
      if (typeof srv.referer === 'string' && srv.referer.trim()) {
        headers.Referer = srv.referer.trim();
      }
      if (typeof srv.user_agent === 'string' && srv.user_agent.trim()) {
        headers['User-Agent'] = srv.user_agent.trim();
      }
      result.push({
        id: name.toLowerCase(),
        name,
        url,
        logo,
        group,
        headers,
      });
    }
  }
  return result;
}

export function liveCategoryOf(channel: LiveChannel): string {
  const group = (channel.group ?? '').toLowerCase();
  const name = channel.name.toLowerCase();
  if (
    group.includes('sport') ||
    group.includes('football') ||
    group.includes('cricket') ||
    name.includes('sports') ||
    name.includes('cricket')
  ) {
    return 'Sports';
  }
  if (group.includes('bdix')) return 'BDIX';
  if (group.includes('bangla') || group === 'bangladesh') return 'Bangla';
  if (group.includes('news')) return 'News';
  if (group.includes('kid')) return 'Kids';
  if (group.includes('music')) return 'Music';
  if (group.includes('radio')) return 'Radio';
  if (group.includes('relig')) return 'Religious';
  if (group.includes('hindi') || group === 'india') return 'Hindi';
  if (group.includes('english')) return 'English';
  if (group.includes('urd')) return 'Urdu';
  return 'Other';
}

export function liveCategoryFor(def: LiveSourceDef, channel: LiveChannel): string {
  return def.kind === 'json' ? channel.group || 'Other' : liveCategoryOf(channel);
}

export function deduplicateChannels(channels: LiveChannel[]): LiveChannel[] {
  const byId = new Map<string, LiveChannel>();
  for (const ch of channels) {
    if (!byId.has(ch.id)) {
      byId.set(ch.id, ch);
    }
  }
  return Array.from(byId.values());
}
