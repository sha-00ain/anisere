const SERVER_URL_KEY = 'anisere_server_url_v1';

export type BackendState = 'unknown' | 'online' | 'offline';

let backendState: BackendState = 'unknown';

export function isCapacitorNative(): boolean {
  if (typeof window === 'undefined') return false;
  const cap = (window as unknown as { Capacitor?: { isNativePlatform?: () => boolean } }).Capacitor;
  return Boolean(cap?.isNativePlatform?.());
}

export function getCustomServerUrl(): string {
  try {
    const raw = window.localStorage.getItem(SERVER_URL_KEY) || '';
    return raw.trim().replace(/\/+$/, '');
  } catch {
    return '';
  }
}

export function setCustomServerUrl(url: string): void {
  const cleaned = url.trim().replace(/\/+$/, '');
  try {
    if (cleaned) {
      window.localStorage.setItem(SERVER_URL_KEY, cleaned);
    } else {
      window.localStorage.removeItem(SERVER_URL_KEY);
    }
  } catch {
    // ignore storage errors
  }
  backendState = 'unknown';
}

export function apiUrl(path: string): string {
  const base = getCustomServerUrl();
  if (!base) return path;
  return `${base}${path.startsWith('/') ? path : `/${path}`}`;
}

export function getBackendState(): BackendState {
  if (backendState !== 'unknown') return backendState;
  // On Capacitor APK without a custom server URL, there is no local Express backend.
  if (isCapacitorNative() && !getCustomServerUrl()) {
    backendState = 'offline';
  }
  return backendState;
}

export function isBackendAvailable(): boolean {
  return getBackendState() !== 'offline';
}

export function markBackendOnline(): void {
  backendState = 'online';
}

export function markBackendOffline(): void {
  backendState = 'offline';
}

export function resetBackendState(): void {
  backendState = 'unknown';
}

/**
 * Resolves a proxy route if a backend server is reachable, otherwise returns
 * the raw direct stream URL so Android APK / static builds play natively.
 */
export function resolveProxyUrl(proxyPath: string, rawUrl: string): string {
  if (!isBackendAvailable()) {
    return rawUrl;
  }
  return apiUrl(proxyPath);
}

/**
 * Checks whether a Response looks like JSON (and not an SPA HTML fallback page).
 */
export async function parseJsonSafely<T>(
  res: Response
): Promise<{ ok: true; data: T } | { ok: false; isHtml: boolean }> {
  const ct = (res.headers.get('content-type') || '').toLowerCase();
  const text = await res.text();
  const trimmed = text.trimStart();
  const looksHtml =
    ct.includes('text/html') ||
    trimmed.startsWith('<!doctype') ||
    trimmed.startsWith('<!DOCTYPE') ||
    trimmed.startsWith('<html');

  if (looksHtml) {
    return { ok: false, isHtml: true };
  }
  try {
    return { ok: true, data: JSON.parse(text) as T };
  } catch {
    return { ok: false, isHtml: false };
  }
}

export function isHtmlLikeResponse(res: Response): boolean {
  const ct = (res.headers.get('content-type') || '').toLowerCase();
  return ct.includes('text/html');
}
