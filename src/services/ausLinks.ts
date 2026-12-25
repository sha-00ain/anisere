import aethryonLogo from '../assets/aethryon-logo.png';

export interface DeveloperCredit {
  name: string;
  role?: string;
}

export const AETHRYON_BRAND = {
  companyName: 'Aethryon Labs',
  logoUrl: aethryonLogo,
  // Structured as a list so additional developers can be added later without UI redesign
  developers: [{ name: 'Md. Shakil Hossain' }] as DeveloperCredit[],
  appSourceId: 'com.anisere.anisere',
  ausBaseUrl: 'https://aus-update-server.anfat-ahmed.workers.dev',
  feedbackEndpoint: 'https://aus-update-server.anfat-ahmed.workers.dev/v1/feedback',
};

export interface CentralLinks {
  get_in_touch_url: string;
  support_url: string;
}

interface StoredLinksDoc {
  schema_version: 1;
  config_version: number;
  links: CentralLinks;
  updated_at?: string;
  etag?: string;
  lastCheckedAt?: number;
}

const DEFAULT_LINKS: CentralLinks = {
  get_in_touch_url: 'https://aethryon-labs.sh010.workers.dev/',
  support_url: 'https://aethryon-labs.sh010.workers.dev/support/',
};

const STORAGE_KEY = 'aus.links';
const WELCOME_KEY = 'anisere_welcome_done_v1';
const MAX_PAYLOAD_BYTES = 8 * 1024; // 8 KiB limit per central-links spec
const REFRESH_INTERVAL_MS = 6 * 60 * 60 * 1000; // 6 hours

function isValidPublicHttpsUrl(raw: unknown): raw is string {
  if (typeof raw !== 'string' || !raw.trim() || raw.length > 2048) return false;
  try {
    const parsed = new URL(raw.trim());
    if (parsed.protocol !== 'https:') return false;
    if (parsed.username || parsed.password) return false;
    const host = parsed.hostname.toLowerCase();
    if (!host || host === 'localhost' || host === '127.0.0.1' || host === '::1') return false;
    if (/^(10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.)/.test(host)) return false;
    return true;
  } catch {
    return false;
  }
}

function readStored(): StoredLinksDoc | null {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw || raw.length > MAX_PAYLOAD_BYTES * 2) return null;
    const parsed = JSON.parse(raw) as Partial<StoredLinksDoc>;
    if (
      parsed.schema_version !== 1 ||
      typeof parsed.config_version !== 'number' ||
      !Number.isInteger(parsed.config_version) ||
      parsed.config_version < 1 ||
      !parsed.links ||
      !isValidPublicHttpsUrl(parsed.links.get_in_touch_url) ||
      !isValidPublicHttpsUrl(parsed.links.support_url)
    ) {
      return null;
    }
    return parsed as StoredLinksDoc;
  } catch {
    return null;
  }
}

function writeStored(doc: StoredLinksDoc): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(doc));
  } catch {
    // ignore storage quota errors
  }
}

export function getCurrentAusLinks(): CentralLinks {
  const stored = readStored();
  if (stored) {
    return {
      get_in_touch_url: stored.links.get_in_touch_url,
      support_url: stored.links.support_url,
    };
  }
  return { ...DEFAULT_LINKS };
}

let refreshInFlight: Promise<CentralLinks> | null = null;

/**
 * Fetches latest published links from AUS in the background using ETag caching.
 * Sends zero user identifiers and never throws.
 */
export function refreshAusLinks(force = false): Promise<CentralLinks> {
  const stored = readStored();
  const now = Date.now();
  if (!force && stored?.lastCheckedAt && now - stored.lastCheckedAt < REFRESH_INTERVAL_MS) {
    return Promise.resolve(getCurrentAusLinks());
  }
  if (refreshInFlight) return refreshInFlight;

  refreshInFlight = (async () => {
    try {
      const headers: Record<string, string> = { Accept: 'application/json' };
      if (stored?.etag) {
        headers['If-None-Match'] = stored.etag;
      }
      const res = await fetch(`${AETHRYON_BRAND.ausBaseUrl}/v1/links`, {
        method: 'GET',
        headers,
        credentials: 'omit',
        referrerPolicy: 'no-referrer',
      });

      if (res.status === 304 && stored) {
        writeStored({ ...stored, lastCheckedAt: now });
        return stored.links;
      }
      if (!res.ok) {
        return getCurrentAusLinks();
      }

      const text = await res.text();
      if (text.length === 0 || new Blob([text]).size > MAX_PAYLOAD_BYTES) {
        return getCurrentAusLinks();
      }

      const payload = JSON.parse(text) as {
        schema_version?: unknown;
        config_version?: unknown;
        links?: { get_in_touch_url?: unknown; support_url?: unknown };
        updated_at?: unknown;
      };

      const version = payload.config_version;
      if (
        payload.schema_version !== 1 ||
        typeof version !== 'number' ||
        !Number.isInteger(version) ||
        version < 1
      ) {
        return getCurrentAusLinks();
      }
      if (stored && version < stored.config_version) {
        return getCurrentAusLinks();
      }

      const getInTouch = payload.links?.get_in_touch_url;
      const support = payload.links?.support_url;
      if (!isValidPublicHttpsUrl(getInTouch) || !isValidPublicHttpsUrl(support)) {
        return getCurrentAusLinks();
      }

      const nextDoc: StoredLinksDoc = {
        schema_version: 1,
        config_version: version,
        links: {
          get_in_touch_url: getInTouch.trim(),
          support_url: support.trim(),
        },
        updated_at: typeof payload.updated_at === 'string' ? payload.updated_at : undefined,
        etag: res.headers.get('etag') || undefined,
        lastCheckedAt: now,
      };
      writeStored(nextDoc);
      return nextDoc.links;
    } catch {
      return getCurrentAusLinks();
    } finally {
      refreshInFlight = null;
    }
  })();

  return refreshInFlight;
}

export function openSafeExternalUrl(url: string): boolean {
  if (!isValidPublicHttpsUrl(url)) return false;
  try {
    const a = document.createElement('a');
    a.href = url;
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    return true;
  } catch {
    return false;
  }
}

export function hasSeenWelcome(): boolean {
  try {
    return window.localStorage.getItem(WELCOME_KEY) === '1';
  } catch {
    return true;
  }
}

export function markWelcomeSeen(): void {
  try {
    window.localStorage.setItem(WELCOME_KEY, '1');
  } catch {
    // ignore storage errors
  }
}
