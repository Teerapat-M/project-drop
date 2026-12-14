import { describe, expect, it } from 'vitest';
import {
  PAST_DEPART_MESSAGE,
  bangkokLocalToIso,
  defaultDepartLocal,
  isPastDepartLocal,
} from './departAt';

describe('defaultDepartLocal', () => {
  it('is the next :00 or :30 at least 1 hour ahead in Asia/Bangkok', () => {
    const now = new Date('2026-12-14T07:07:00.000Z'); // 14:07 Bangkok
    expect(defaultDepartLocal(now)).toBe('2026-12-14T15:30');
    const onTheHour = new Date('2026-12-14T07:00:00.000Z'); // 14:00 BKK +1h = 15:00
    expect(defaultDepartLocal(onTheHour)).toBe('2026-12-14T15:00');
  });

  it('is always in the future and on a half-hour grid', () => {
    const value = defaultDepartLocal();
    expect(value).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:(00|30)$/);
    expect(isPastDepartLocal(value)).toBe(false);
    const iso = bangkokLocalToIso(value);
    expect(iso).not.toBeNull();
    expect(new Date(iso!).getTime()).toBeGreaterThan(Date.now() + 59 * 60 * 1000);
  });
});

describe('isPastDepartLocal', () => {
  it('rejects a Bangkok local datetime that is already past', () => {
    expect(isPastDepartLocal('2026-11-14T08:00', new Date('2026-12-14T07:00:00.000Z'))).toBe(true);
    expect(isPastDepartLocal('2026-12-14T16:00', new Date('2026-12-14T07:00:00.000Z'))).toBe(false);
    expect(PAST_DEPART_MESSAGE).toMatch(/อนาคต/);
  });

  it('returns null for garbage instead of throwing', () => {
    expect(bangkokLocalToIso('garbage')).toBeNull();
    expect(() => bangkokLocalToIso('garbage')).not.toThrow();
  });

  it('accepts seconds and compares at minute precision', () => {
    const now = new Date('2026-12-14T07:00:30.000Z'); // 14:00:30 Bangkok
    expect(isPastDepartLocal('2026-12-14T16:00:00', now)).toBe(false);
    expect(isPastDepartLocal('2026-12-14T14:00:45', now)).toBe(true);
    expect(isPastDepartLocal('2026-12-14T14:01:00', now)).toBe(false);
  });
});
