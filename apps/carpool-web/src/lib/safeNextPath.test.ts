import { describe, expect, it } from 'vitest';
import { safeNextPath } from './safeNextPath';

const ORIGIN = 'http://localhost:3000';

describe('safeNextPath', () => {
  it('keeps internal paths', () => {
    expect(safeNextPath('/my-trips', ORIGIN)).toBe('/my-trips');
    expect(safeNextPath('/trips/new?kind=taxi', ORIGIN)).toBe('/trips/new?kind=taxi');
    expect(safeNextPath('/trips/abc/fare#pay', ORIGIN)).toBe('/trips/abc/fare#pay');
  });

  it('does not double-decode query values', () => {
    expect(safeNextPath('/search?q=a%26b', ORIGIN)).toBe('/search?q=a%26b');
  });

  it('caps length at 512', () => {
    expect(safeNextPath(`/${'a'.repeat(511)}`, ORIGIN)).toBe(`/${'a'.repeat(511)}`);
    expect(safeNextPath(`/${'a'.repeat(512)}`, ORIGIN)).toBe('/');
  });

  it('allows encoded spaces in a same-origin path and query', () => {
    expect(safeNextPath('/my%20trips', ORIGIN)).toBe('/my%20trips');
    expect(safeNextPath('/search?q=hello%20world', ORIGIN)).toBe('/search?q=hello%20world');
    expect(safeNextPath('/my trips', ORIGIN)).toBe('/my%20trips');
    expect(safeNextPath('/search?q=hello world', ORIGIN)).toBe('/search?q=hello%20world');
  });

  it('rejects tab, LF, and CR (including percent-decoded next values)', () => {
    expect(safeNextPath('/\t/evil.com', ORIGIN)).toBe('/');
    expect(safeNextPath('/\n/evil.com', ORIGIN)).toBe('/');
    expect(safeNextPath('/\r/evil.com', ORIGIN)).toBe('/');
    expect(safeNextPath('/%09/evil.com', ORIGIN)).toBe('/');
    expect(safeNextPath('/%0A/evil.com', ORIGIN)).toBe('/');
    expect(safeNextPath('/%0D/evil.com', ORIGIN)).toBe('/');
  });

  it('rejects scheme, protocol-relative, backslash, mixed-case scheme, and empty', () => {
    expect(safeNextPath(null, ORIGIN)).toBe('/');
    expect(safeNextPath('', ORIGIN)).toBe('/');
    expect(safeNextPath('https://evil.example', ORIGIN)).toBe('/');
    expect(safeNextPath('HTTPS://evil.example', ORIGIN)).toBe('/');
    expect(safeNextPath('JaVaScRiPt:alert(1)', ORIGIN)).toBe('/');
    expect(safeNextPath('//evil.example', ORIGIN)).toBe('/');
    expect(safeNextPath('/\\evil', ORIGIN)).toBe('/');
    expect(safeNextPath('\\windows', ORIGIN)).toBe('/');
    expect(safeNextPath('javascript:alert(1)', ORIGIN)).toBe('/');
    expect(safeNextPath('/foo://bar', ORIGIN)).toBe('/');
  });
});
