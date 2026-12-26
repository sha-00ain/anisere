export type BackendState = 'unknown' | 'online' | 'offline';

let backendState: BackendState = 'unknown';

export function isCapacitorNative(): boolean {
  if (typeof window === 'undefined') return false;
  const cap = (window as unknown as { Capacitor?: { isNativePlatform?: () => boolean } }).Capacitor;
  return Boolean(cap?.isNativePlatform?.());
}

export function isTauriNative(): boolean {
  if (typeof window === 'undefined') return false;
  const w = window as unknown as { __TAURI_INTERNALS__?: unknown; __TAURI__?: unknown };
  return (
    Boolean(w.__TAURI_INTERNALS__ || w.__TAURI__) ||
    window.location.hostname === 'tauri.localhost' ||
    window.location.protocol === 'tauri:'
  );
}

/**
 * Reads the TMDB API key injected at build time from GitHub Secrets (`VITE_TMDB_API_KEY`).
 * Never hardcoded in source code.
 */
export function getEmbeddedTmdbKey(): string {
  try {
    const key = (import.meta.env.VITE_TMDB_API_KEY as string | undefined) || '';
    return key.trim();
  } catch {
    return '';
  }
}

export function apiUrl(path: string): string {
  return path.startsWith('/') ? path : `/${path}`;
}

export function getBackendState(): BackendState {
  if (backendState !== 'unknown') return backendState;
  // On Capacitor APK there is no local Express server; use built-in native engines directly.
  if (isCapacitorNative()) {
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

/**
 * Resolves a proxy route if the local built-in server is running, otherwise returns
 * the raw stream URL directly so Android/TV/Desktop plays natively.
 */
export function resolveProxyUrl(proxyPath: string, rawUrl: string): string {
  if (!isBackendAvailable()) {
    return rawUrl;
  }
  return apiUrl(proxyPath);
}

/**
 * Safely checks whether a Response is JSON (not an SPA HTML fallback page).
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
