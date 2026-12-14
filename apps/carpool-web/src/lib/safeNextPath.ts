/** Internal path only: same origin, no scheme, no controls/whitespace. */

const MAX_LEN = 512;

function defaultOrigin(): string {
  if (typeof window !== 'undefined' && window.location?.origin) {
    return window.location.origin;
  }
  return 'http://localhost';
}

function hasCcOrSpace(s: string): boolean {
  for (let i = 0; i < s.length; i += 1) {
    const c = s.charCodeAt(i);
    if (c <= 32 || c === 127) return true;
  }
  return /\s/.test(s);
}

function hasControls(s: string): boolean {
  if (hasCcOrSpace(s)) return true;
  try {
    const decoded = decodeURIComponent(s);
    return decoded !== s && hasCcOrSpace(decoded);
  } catch {
    return true;
  }
}

export function safeNextPath(raw: string | null | undefined, origin = defaultOrigin()): string {
  if (raw == null || raw === '') return '/';
  // URLSearchParams already decodes once — do not decodeURIComponent again.
  if (raw.length > MAX_LEN) return '/';
  if (hasControls(raw) || raw.includes('\\') || raw.includes('://')) return '/';

  try {
    const base = new URL(origin);
    const url = new URL(raw, base);
    if (url.origin !== base.origin) return '/';
    const next = `${url.pathname}${url.search}${url.hash}`;
    if (!next.startsWith('/') || next.startsWith('//')) return '/';
    if (hasControls(next) || next.includes('\\') || next.includes('://')) return '/';
    return next;
  } catch {
    return '/';
  }
}
