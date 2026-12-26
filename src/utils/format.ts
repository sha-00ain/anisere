export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let value = bytes;
  let unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  return `${unitIndex === 0 ? value.toFixed(0) : value.toFixed(1)} ${units[unitIndex]}`;
}

export function formatSpeed(bytesPerSec: number): string {
  return `${formatBytes(bytesPerSec)}/s`;
}

export function formatDuration(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds < 0) return '0:00';
  const total = Math.floor(seconds);
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  if (h > 0) {
    return `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
  }
  return `${m}:${String(s).padStart(2, '0')}`;
}

export function normalizeBaseUrl(input: string): string | null {
  let text = input.trim();
  if (!text) return null;
  if (!text.includes('://')) {
    text = `http://${text}`;
  }
  try {
    const uri = new URL(text);
    if (!uri.hostname || (uri.protocol !== 'http:' && uri.protocol !== 'https:')) {
      return null;
    }
    const p = uri.pathname ? (uri.pathname.endsWith('/') ? uri.pathname : `${uri.pathname}/`) : '/';
    const portPart = uri.port ? `:${uri.port}` : '';
    return `${uri.protocol}//${uri.hostname}${portPart}${p}`;
  } catch {
    return null;
  }
}

export function expandCidr(input: string, maxHosts = 64): string[] {
  const trimmed = input.trim();
  const match = trimmed.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?:\/(\d{1,2}))?$/);
  if (!match) return [];
  const octets = [Number(match[1]), Number(match[2]), Number(match[3]), Number(match[4])];
  if (octets.some((n) => n < 0 || n > 255)) return [];
  const prefix = match[5] !== undefined ? Number(match[5]) : 32;
  if (prefix < 16 || prefix > 32) return [];
  const baseIp =
    ((octets[0] << 24) >>> 0) +
    ((octets[1] << 16) >>> 0) +
    ((octets[2] << 8) >>> 0) +
    octets[3];
  const hostBits = 32 - prefix;
  const count = Math.min(maxHosts, hostBits === 0 ? 1 : Math.pow(2, hostBits));
  const mask = hostBits === 0 ? 0xffffffff : (~((1 << hostBits) - 1)) >>> 0;
  const network = (baseIp & mask) >>> 0;
  const results: string[] = [];
  for (let i = 0; i < count; i++) {
    const ip = (network + i) >>> 0;
    const host = [
      (ip >>> 24) & 255,
      (ip >>> 16) & 255,
      (ip >>> 8) & 255,
      ip & 255,
    ].join('.');
    results.push(`http://${host}/`);
  }
  return results;
}
