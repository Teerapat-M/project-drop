/** Create-trip departure in Asia/Bangkok wall clock (datetime-local, no TZ suffix). */

export const BANGKOK_TZ = 'Asia/Bangkok';
const BANGKOK_OFFSET_MS = 7 * 60 * 60 * 1000;
const HALF_HOUR_MS = 30 * 60 * 1000;
const HOUR_MS = 60 * 60 * 1000;
const MINUTE_MS = 60 * 1000;

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

function floorMinute(ms: number): number {
  return Math.floor(ms / MINUTE_MS) * MINUTE_MS;
}

/** Bangkok wall-clock `YYYY-MM-DDTHH:mm` from a UTC-shifted fake epoch. */
function formatBangkokLocal(shiftedUtcMs: number): string {
  const d = new Date(shiftedUtcMs);
  return `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}T${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}`;
}

function parseBangkokLocal(local: string): number | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?$/.exec(local.trim());
  if (!m) return null;
  const sec = m[6] ?? '00';
  const iso = `${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${sec}+07:00`;
  const t = new Date(iso).getTime();
  return Number.isFinite(t) ? t : null;
}

/** Next :00 or :30 at least 1 hour from `now`, Asia/Bangkok. */
export function defaultDepartLocal(now = new Date()): string {
  const bangkokMs = now.getTime() + BANGKOK_OFFSET_MS;
  const min = bangkokMs + HOUR_MS;
  const rounded = Math.ceil(min / HALF_HOUR_MS) * HALF_HOUR_MS;
  return formatBangkokLocal(rounded);
}

export function bangkokLocalToIso(local: string): string {
  const t = parseBangkokLocal(local);
  if (t == null) return new Date(NaN).toISOString();
  return new Date(t).toISOString();
}

export function isPastDepartLocal(local: string, now = new Date()): boolean {
  const t = parseBangkokLocal(local);
  if (t == null) return true;
  return floorMinute(t) <= floorMinute(now.getTime());
}

export const PAST_DEPART_MESSAGE = 'เวลาออกเดินทางต้องเป็นอนาคต';
