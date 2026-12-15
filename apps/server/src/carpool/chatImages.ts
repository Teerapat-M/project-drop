import { createHash, timingSafeEqual } from 'node:crypto';
import type { Express, Request, Response } from 'express';
import { createClient } from '@supabase/supabase-js';
import { getSupabaseConfig } from '../config';

export const CHAT_IMAGE_BUCKET = 'carpool-chat-images';
export const CHAT_IMAGE_CLEANUP_PATH = '/internal/carpool-chat-images/cleanup';
export const CHAT_IMAGE_CLEANUP_RATE_MAX = 5;
export const CHAT_IMAGE_CLEANUP_RATE_WINDOW_MS = 60_000;

export type ChatImageCleanupDeps = {
  secret?: string;
  listOrphans?: () => Promise<string[]>;
  stillOrphan?: (name: string) => Promise<boolean>;
  remove?: (names: string[]) => Promise<number>;
  now?: () => number;
};

export function getChatImageCronSecret(): string {
  return process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET ?? '';
}

const rateHits: number[] = [];

export function resetChatImageCleanupRateLimit(): void {
  rateHits.length = 0;
}

function overRateLimit(now: number): boolean {
  const cutoff = now - CHAT_IMAGE_CLEANUP_RATE_WINDOW_MS;
  while (rateHits.length > 0 && rateHits[0] < cutoff) rateHits.shift();
  if (rateHits.length >= CHAT_IMAGE_CLEANUP_RATE_MAX) return true;
  rateHits.push(now);
  return false;
}

export function bearerMatches(header: string, secret: string): boolean {
  const a = createHash('sha256').update(header).digest();
  const b = createHash('sha256').update(`Bearer ${secret}`).digest();
  return timingSafeEqual(a, b);
}

function serviceClient() {
  const { url, serviceRoleKey } = getSupabaseConfig();
  if (!url || !serviceRoleKey) return null;
  return createClient(url, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
}

function namesFromRpc(data: unknown): string[] {
  if (!Array.isArray(data)) return [];
  return data.flatMap((row) => {
    if (typeof row === 'string' && row) return [row];
    if (row && typeof row === 'object' && 'name' in row) {
      const name = (row as { name: unknown }).name;
      return typeof name === 'string' && name ? [name] : [];
    }
    return [];
  });
}

async function defaultListOrphans(): Promise<string[]> {
  const client = serviceClient();
  if (!client) throw new Error('supabase service role is not configured');
  const { data, error } = await client.rpc('carpool_list_chat_image_orphans');
  if (error) throw error;
  return namesFromRpc(data);
}

async function defaultStillOrphan(name: string): Promise<boolean> {
  const client = serviceClient();
  if (!client) throw new Error('supabase service role is not configured');
  const { data, error } = await client.rpc('carpool_chat_image_is_orphan', {
    p_name: name,
  });
  if (error) throw error;
  return data === true;
}

async function defaultRemove(names: string[]): Promise<number> {
  if (names.length === 0) return 0;
  const client = serviceClient();
  if (!client) throw new Error('supabase service role is not configured');
  const { error } = await client.storage.from(CHAT_IMAGE_BUCKET).remove(names);
  if (error) throw error;
  return names.length;
}

export async function runChatImageCleanup(
  deps: ChatImageCleanupDeps = {},
): Promise<{ removed: number; names: string[] }> {
  const list = deps.listOrphans ?? defaultListOrphans;
  const stillOrphan = deps.stillOrphan ?? defaultStillOrphan;
  const remove = deps.remove ?? defaultRemove;
  const listed = await list();
  const names: string[] = [];
  for (const name of listed) {
    if (await stillOrphan(name)) names.push(name);
  }
  if (names.length === 0) return { removed: 0, names: [] };
  const removed = await remove(names);
  return { removed, names };
}

export function mountCarpoolChatImageCleanup(
  app: Express,
  deps: ChatImageCleanupDeps = {},
): void {
  app.post(CHAT_IMAGE_CLEANUP_PATH, async (req: Request, res: Response) => {
    const secret = deps.secret ?? getChatImageCronSecret();
    if (!secret) {
      res.status(503).json({ error: 'cleanup not configured' });
      return;
    }
    const now = deps.now ?? Date.now;
    if (overRateLimit(now())) {
      res.status(429).json({ error: 'rate limited' });
      return;
    }
    const header = req.get('authorization') ?? '';
    if (!bearerMatches(header, secret)) {
      res.status(401).json({ error: 'unauthorized' });
      return;
    }
    try {
      const result = await runChatImageCleanup(deps);
      res.status(200).json({ removed: result.removed });
    } catch {
      res.status(503).json({ error: 'cleanup failed' });
    }
  });
}
