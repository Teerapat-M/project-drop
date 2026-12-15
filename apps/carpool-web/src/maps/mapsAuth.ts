/** Google Maps JS auth / referrer failure. Script can load, then reject the key. */

type Listener = () => void;

const listeners = new Set<Listener>();
let failed = false;
let hooked = false;

const MAPS_HOSTS = new Set(['maps.googleapis.com', 'maps.gstatic.com']);
const NAMED_MAPS_ERROR =
  /RefererNotAllowedMapError|InvalidKeyMapError|ApiNotActivatedMapError|gm_authFailure/i;
const SET_AT = /Cannot read properties of undefined \(reading 'setAt'\)/i;
const URL_TOKEN = /https?:\/\/[^\s)'"]+/gi;

export function isMapsAuthFailed(): boolean {
  return failed;
}

export function markMapsAuthFailed(): void {
  if (failed) return;
  failed = true;
  listeners.forEach((fn) => {
    fn();
  });
}

export function subscribeMapsAuthFailure(fn: Listener): () => void {
  listeners.add(fn);
  if (failed) fn();
  return () => {
    listeners.delete(fn);
  };
}

function hostnameOf(raw: string): string | null {
  const cleaned = raw.replace(/:\d+(?::\d+)?$/, '');
  try {
    return new URL(cleaned).hostname.toLowerCase();
  } catch {
    return null;
  }
}

/** True only when a parsed URL host is exactly maps.googleapis.com or maps.gstatic.com. */
export function isMapsScriptOrigin(source: string): boolean {
  const tokens: string[] = [...(source.match(URL_TOKEN) ?? [])];
  if (/^\s*https?:\/\//i.test(source) && tokens.length === 0) {
    tokens.push(source.trim());
  }
  for (const token of tokens) {
    const host = hostnameOf(token);
    if (host && MAPS_HOSTS.has(host)) return true;
  }
  return false;
}

/** Named Maps auth errors, or setAt only when the stack/filename is Maps JS. */
export function mapsErrorIsAuthFailure(message: string, source = ''): boolean {
  if (NAMED_MAPS_ERROR.test(message)) return true;
  if (SET_AT.test(message) && isMapsScriptOrigin(source)) return true;
  return false;
}

export function installMapsAuthFailureHook(): void {
  if (hooked || typeof window === 'undefined') return;
  hooked = true;
  const w = window as Window & { gm_authFailure?: () => void };
  const prev = w.gm_authFailure;
  w.gm_authFailure = () => {
    markMapsAuthFailed();
    prev?.();
  };
  window.addEventListener('error', (event) => {
    const err = event.error;
    const stack = err instanceof Error ? (err.stack ?? '') : '';
    const source = `${event.filename ?? ''} ${stack}`;
    const msg = String(event.message ?? err ?? '');
    if (mapsErrorIsAuthFailure(msg, source)) markMapsAuthFailed();
  });
}

/** Test-only. */
export function resetMapsAuthFailure(): void {
  failed = false;
  hooked = false;
  listeners.clear();
}
