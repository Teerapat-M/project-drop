import { afterEach, describe, expect, it } from 'vitest';
import { GoogleMapProvider, resetGoogleMapsLoader } from './GoogleMapProvider';
import { markMapsAuthFailed, resetMapsAuthFailure } from './mapsAuth';

describe('GoogleMapProvider failed API', () => {
  afterEach(() => {
    resetMapsAuthFailure();
    resetGoogleMapsLoader();
  });

  it('does not throw setAt when Maps JS is missing or rejected', () => {
    markMapsAuthFailed();
    const provider = new GoogleMapProvider('test-key');
    expect(provider.available).toBe(false);
    const host = document.createElement('div');
    const map = provider.renderMap(host, { center: { lat: 13.75, lng: 100.5 } });
    expect(() => map.setPath([{ lat: 13.75, lng: 100.5 }, { lat: 14, lng: 100.6 }], 'abc')).not.toThrow();
    expect(() => map.setCenter({ lat: 13.7, lng: 100.5 })).not.toThrow();
    expect(host.textContent).toMatch(/ระบบจะคำนวณระยะอ้อมให้/);
    const marker = provider.renderMarker(map, { position: { lat: 13.75, lng: 100.5 } });
    expect(() => marker.setPosition({ lat: 13.8, lng: 100.5 })).not.toThrow();
    marker.destroy();
    map.destroy();
  });

  it('renders a placeholder instead of constructing Map/Polyline when google.maps is incomplete', () => {
    const provider = new GoogleMapProvider('test-key');
    const host = document.createElement('div');
    (window as Window & { google?: { maps?: Record<string, unknown> } }).google = { maps: {} };
    const map = provider.renderMap(host, {
      center: { lat: 13.75, lng: 100.5 },
      path: [{ lat: 13.75, lng: 100.5 }, { lat: 14, lng: 100.6 }],
    });
    expect(host.textContent).toMatch(/ระบบจะคำนวณระยะอ้อมให้/);
    expect(() => map.setPath([{ lat: 1, lng: 2 }])).not.toThrow();
    delete (window as Window & { google?: unknown }).google;
  });
});
