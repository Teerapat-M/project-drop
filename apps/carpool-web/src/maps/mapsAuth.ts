/** Google Maps JS auth / referrer failure. Script can load, then reject the key. */

type Listener = () => void;

const listeners = new Set<Listener>();
let failed = false;
let hooked = false;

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

function looksLikeMapsFailure(message: string): boolean {
  return /RefererNotAllowedMapError|InvalidKeyMapError|ApiNotActivatedMapError|gm_authFailure|Cannot read properties of undefined \(reading 'setAt'\)/i.test(
    message,
  );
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
    const msg = String(event.message ?? event.error ?? '');
    if (looksLikeMapsFailure(msg)) markMapsAuthFailed();
  });
}

/** Test-only. */
export function resetMapsAuthFailure(): void {
  failed = false;
  hooked = false;
  listeners.clear();
}
