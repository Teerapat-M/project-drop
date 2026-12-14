import { afterEach, describe, expect, it } from 'vitest';
import {
  installMapsAuthFailureHook,
  isMapsAuthFailed,
  markMapsAuthFailed,
  resetMapsAuthFailure,
  subscribeMapsAuthFailure,
} from './mapsAuth';

describe('mapsAuth', () => {
  afterEach(() => {
    resetMapsAuthFailure();
    delete (window as Window & { gm_authFailure?: () => void }).gm_authFailure;
  });

  it('gm_authFailure marks the API as failed and notifies listeners', () => {
    const seen: boolean[] = [];
    installMapsAuthFailureHook();
    const unsub = subscribeMapsAuthFailure(() => seen.push(true));
    expect(isMapsAuthFailed()).toBe(false);
    (window as Window & { gm_authFailure?: () => void }).gm_authFailure?.();
    expect(isMapsAuthFailed()).toBe(true);
    expect(seen).toEqual([true]);
    unsub();
  });

  it('setAt / RefererNotAllowedMapError window errors also fail closed', () => {
    installMapsAuthFailureHook();
    window.dispatchEvent(
      new ErrorEvent('error', {
        message: "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
      }),
    );
    expect(isMapsAuthFailed()).toBe(true);
    resetMapsAuthFailure();
    installMapsAuthFailureHook();
    window.dispatchEvent(new ErrorEvent('error', { message: 'RefererNotAllowedMapError' }));
    expect(isMapsAuthFailed()).toBe(true);
  });

  it('markMapsAuthFailed is idempotent', () => {
    let n = 0;
    subscribeMapsAuthFailure(() => {
      n += 1;
    });
    markMapsAuthFailed();
    markMapsAuthFailed();
    expect(n).toBe(1);
  });
});
