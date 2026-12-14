import { describe, expect, it } from 'vitest';
import { safeNextPath } from './safeNextPath';

describe('safeNextPath', () => {
  it('keeps internal paths', () => {
    expect(safeNextPath('/my-trips')).toBe('/my-trips');
    expect(safeNextPath('/trips/new?kind=taxi')).toBe('/trips/new?kind=taxi');
    expect(safeNextPath('/trips/abc/fare#pay')).toBe('/trips/abc/fare#pay');
  });

  it('rejects scheme, protocol-relative, backslash, and empty', () => {
    expect(safeNextPath(null)).toBe('/');
    expect(safeNextPath('')).toBe('/');
    expect(safeNextPath('https://evil.example')).toBe('/');
    expect(safeNextPath('//evil.example')).toBe('/');
    expect(safeNextPath('/\\evil')).toBe('/');
    expect(safeNextPath('\\windows')).toBe('/');
    expect(safeNextPath('javascript:alert(1)')).toBe('/');
    expect(safeNextPath('/foo://bar')).toBe('/');
  });
});
