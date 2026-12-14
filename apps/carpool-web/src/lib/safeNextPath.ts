/** Internal path only: same origin, no scheme, no raw control characters. */

const MAX_LEN = 512;

function defaultOrigin(): string {
  if (typeof window !== 'undefined' && window.location?.origin) {
    return window.location.origin;
  }
  return 'http://localhost';
}

/** Tab/LF/CR and other C0 controls; space (32) is allowed. */
function hasRawControls(s: string): boolean {
  for (let i = 0; i < s.length; i += 1) {
    const c = s.charCodeAt(i);
    if (c < 32 || c === 127) return true;
  }
  return false;
}

/** Raw C0, or C0 after one percent-decode (`%09` → tab). Space / `%20` stay allowed. */
function hasDisallowedControls(s: string): boolean {
  if (hasRawControls(s)) return true;
  try {
    return hasRawControls(decodeURIComponent(s));
  } catch {
    return true;
  }
}

export function safeNextPath(raw: string | null | undefined, origin = defaultOrigin()): string {
  if (raw == null || raw === '') return '/';
  // URLSearchParams already decodes once — do not decodeURIComponent the return value.
  if (raw.length > MAX_LEN) return '/';
  if (hasDisallowedControls(raw) || raw.includes('\\') || raw.includes('://')) return '/';

  try {
    const base = new URL(origin);
    const url = new URL(raw, base);
    if (url.origin !== base.origin) return '/';
    const next = `${url.pathname}${url.search}${url.hash}`;
    if (!next.startsWith('/') || next.startsWith('//')) return '/';
    if (hasDisallowedControls(next) || next.includes('\\') || next.includes('://')) return '/';
    return next;
  } catch {
    return '/';
  }
}
