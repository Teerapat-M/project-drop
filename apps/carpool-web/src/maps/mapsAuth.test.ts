import { afterEach, describe, expect, it } from 'vitest';
import {
  installMapsAuthFailureHook,
  isMapsAuthFailed,
  isMapsScriptOrigin,
  mapsErrorIsAuthFailure,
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

  it('setAt from Maps scripts fail closed; setAt from other origins does not', () => {
    expect(
      mapsErrorIsAuthFailure(
        "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
        'https://maps.googleapis.com/maps/api/js',
      ),
    ).toBe(true);
    expect(
      mapsErrorIsAuthFailure(
        "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
        'https://maps.gstatic.com/maps-api-v3/map.js',
      ),
    ).toBe(true);
    expect(
      mapsErrorIsAuthFailure(
        "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
        '/assets/app.js',
      ),
    ).toBe(false);

    installMapsAuthFailureHook();
    window.dispatchEvent(
      new ErrorEvent('error', {
        message: "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
        filename: 'https://example.com/app.js',
      }),
    );
    expect(isMapsAuthFailed()).toBe(false);
    window.dispatchEvent(
      new ErrorEvent('error', {
        message: "Uncaught TypeError: Cannot read properties of undefined (reading 'setAt')",
        filename: 'https://maps.googleapis.com/maps/api/js',
      }),
    );
    expect(isMapsAuthFailed()).toBe(true);
  });

  it('does not treat look-alike hosts or a bare Script error as Maps origin', () => {
    expect(isMapsScriptOrigin('https://maps.googleapis.com.evil.com/maps/api/js')).toBe(false);
    expect(isMapsScriptOrigin('https://evil.com/maps.googleapis.com/x')).toBe(false);
    expect(isMapsScriptOrigin('Script error.')).toBe(false);
    expect(mapsErrorIsAuthFailure('Script error.')).toBe(false);
    expect(mapsErrorIsAuthFailure('Script error.', 'https://maps.googleapis.com.evil.com/x')).toBe(
      false,
    );
    installMapsAuthFailureHook();
    window.dispatchEvent(new ErrorEvent('error', { message: 'Script error.' }));
    expect(isMapsAuthFailed()).toBe(false);
  });

  it('named Maps auth errors fail closed without a filename', () => {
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
