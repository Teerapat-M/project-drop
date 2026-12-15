import { describe, expect, it } from 'vitest';
import { DEMO_HISTORY, DEMO_MY_TRIPS, DEMO_TRIPS, fromNow } from './fixtures';

describe('demo fixtures', () => {
  it('are relative to now: open trips future, past trips behind', () => {
    const now = Date.now();
    for (const t of DEMO_TRIPS) {
      expect(new Date(t.depart_at).getTime()).toBeGreaterThan(now);
    }
    const created = DEMO_MY_TRIPS.find((t) => t.id === 'demo-mine-created')!;
    const booked = DEMO_MY_TRIPS.find((t) => t.id === 'demo-mine-booked')!;
    const pastCreated = DEMO_MY_TRIPS.find((t) => t.id === 'demo-mine-past-created')!;
    const pastBooked = DEMO_MY_TRIPS.find((t) => t.id === 'demo-mine-past-booked')!;
    expect(new Date(created.depart_at).getTime()).toBeGreaterThan(now);
    expect(new Date(booked.depart_at).getTime()).toBeGreaterThan(now);
    expect(new Date(pastCreated.depart_at).getTime()).toBeLessThan(now);
    expect(new Date(pastBooked.depart_at).getTime()).toBeLessThan(now);
    expect(new Date(pastCreated.depart_at).getTime()).toBeGreaterThan(
      new Date(pastBooked.depart_at).getTime(),
    );
    for (const t of DEMO_HISTORY) {
      expect(new Date(t.depart_at).getTime()).toBeLessThan(now);
    }
  });

  it('fromNow offsets the clock', () => {
    const t0 = Date.parse('2026-12-14T00:00:00.000Z');
    expect(fromNow(3_600_000, t0)).toBe('2026-12-14T01:00:00.000Z');
  });
});
