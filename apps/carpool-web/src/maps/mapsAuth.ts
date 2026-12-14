/** Google Maps JS auth / referrer failure. Script can load, then reject the key. */

type Listener = () => void;

const listeners = new Set<Listener>();
let failed = false;
let hooked = false;

const MAPS_ORIGIN = /maps\.googleapis\.com|maps\.gstatic\.com/i;
const NAMED_MAPS_ERROR =
  /RefererNotAllowedMapError|InvalidKeyMapError|ApiNotActivatedMapError|gm_authFailure/i;
const SET_AT = /Cannot read properties of undefined \(reading 'setAt'\)/i;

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

export function isMapsScriptOrigin(source: string): boolean {
  return MAPS_ORIGIN.test(source);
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
