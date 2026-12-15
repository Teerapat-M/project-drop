import type { Express, Request, Response } from 'express';
import { createClient } from '@supabase/supabase-js';
import { getSupabaseConfig } from '../config';

export const CHAT_IMAGE_BUCKET = 'carpool-chat-images';
export const CHAT_IMAGE_CLEANUP_PATH = '/internal/carpool-chat-images/cleanup';

export type ChatImageCleanupDeps = {
  secret?: string;
  listOrphans?: () => Promise<string[]>;
  remove?: (names: string[]) => Promise<number>;
};

export function getChatImageCronSecret(): string {
  return process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET ?? '';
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
  const remove = deps.remove ?? defaultRemove;
  const names = await list();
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
    const header = req.get('authorization') ?? '';
    if (header !== `Bearer ${secret}`) {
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
