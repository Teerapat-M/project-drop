import { useCallback, useEffect, useState } from 'react';
import { getSupabase } from '../supabase';

export const CHAT_IMAGE_BUCKET = 'carpool-chat-images';
export const CHAT_IMAGE_MAX_BYTES = 5 * 1024 * 1024;
export const CHAT_IMAGE_MAX_EDGE = 1600;
export const CHAT_IMAGE_SIGNED_TTL_SEC = 120;
export const CHAT_IMAGE_MIMES = ['image/jpeg', 'image/png', 'image/webp'] as const;

export const CHAT_IMAGE_ERR_TYPE = 'รองรับเฉพาะไฟล์ JPEG, PNG และ WebP';
export const CHAT_IMAGE_ERR_SIZE = 'ไฟล์ต้องไม่เกิน 5 MB';
export const CHAT_IMAGE_ERR_UPLOAD = 'อัปโหลดรูปไม่สำเร็จ';
export const CHAT_IMAGE_ERR_SEND = 'ส่งข้อความไม่สำเร็จ';
export const CHAT_IMAGE_ERR_SIGN = 'โหลดรูปไม่สำเร็จ';
export const CHAT_IMAGE_ERR_RETRY = 'ลองใหม่';
export const CHAT_IMAGE_ERR_CAP = 'ส่งรูปครบจำนวนที่กำหนดแล้ว ลองใหม่ภายหลัง';
export const CHAT_IMAGE_ERR_CLOSED = 'ทริปนี้ปิดแชทแล้ว ส่งรูปไม่ได้';

const THAI_CHAT_IMAGE_ERRORS = new Set([
  CHAT_IMAGE_ERR_TYPE,
  CHAT_IMAGE_ERR_SIZE,
  CHAT_IMAGE_ERR_UPLOAD,
  CHAT_IMAGE_ERR_SEND,
  CHAT_IMAGE_ERR_SIGN,
  CHAT_IMAGE_ERR_CAP,
  CHAT_IMAGE_ERR_CLOSED,
]);

export type ChatImageMime = (typeof CHAT_IMAGE_MIMES)[number];
export type ChatImageExt = 'jpg' | 'png' | 'webp';

const JPEG_MAGIC = [0xff, 0xd8, 0xff];
const PNG_MAGIC = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

function prefixEq(bytes: Uint8Array, prefix: number[]): boolean {
  if (bytes.length < prefix.length) return false;
  return prefix.every((b, i) => bytes[i] === b);
}

function readHead(file: Blob, n = 12): Promise<Uint8Array> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(new Uint8Array(reader.result as ArrayBuffer));
    reader.onerror = () => reject(reader.error ?? new Error('read'));
    reader.readAsArrayBuffer(file.slice(0, n));
  });
}

export function isChatImageMime(mime: string): mime is ChatImageMime {
  return (CHAT_IMAGE_MIMES as readonly string[]).includes(mime);
}

export function extForMime(mime: string): ChatImageExt | null {
  if (mime === 'image/jpeg') return 'jpg';
  if (mime === 'image/png') return 'png';
  if (mime === 'image/webp') return 'webp';
  return null;
}

export async function matchesMagic(file: Blob, mime: string): Promise<boolean> {
  const bytes = await readHead(file, 12);
  if (mime === 'image/jpeg') return prefixEq(bytes, JPEG_MAGIC);
  if (mime === 'image/png') return prefixEq(bytes, PNG_MAGIC);
  if (mime === 'image/webp') {
    return (
      prefixEq(bytes, [0x52, 0x49, 0x46, 0x46]) &&
      bytes.length >= 12 &&
      bytes[8] === 0x57 &&
      bytes[9] === 0x45 &&
      bytes[10] === 0x42 &&
      bytes[11] === 0x50
    );
  }
  return false;
}

export async function validateChatImage(
  file: File,
): Promise<{ ok: true } | { ok: false; error: string }> {
  if (file.size > CHAT_IMAGE_MAX_BYTES) return { ok: false, error: CHAT_IMAGE_ERR_SIZE };
  if (!isChatImageMime(file.type)) return { ok: false, error: CHAT_IMAGE_ERR_TYPE };
  if (!(await matchesMagic(file, file.type))) return { ok: false, error: CHAT_IMAGE_ERR_TYPE };
  return { ok: true };
}

export function fitLongEdge(
  width: number,
  height: number,
  max = CHAT_IMAGE_MAX_EDGE,
): { width: number; height: number } {
  const long = Math.max(width, height);
  if (long <= max) return { width, height };
  const scale = max / long;
  return { width: Math.round(width * scale), height: Math.round(height * scale) };
}

function canvasToBlob(
  canvas: HTMLCanvasElement,
  mime: string,
  quality: number,
): Promise<Blob> {
  return new Promise((resolve, reject) => {
    canvas.toBlob((blob) => {
      if (!blob) reject(new Error('encode'));
      else resolve(blob);
    }, mime, quality);
  });
}

export async function resizeChatImage(
  file: Blob,
  mime: string,
): Promise<{ blob: Blob; mime: string; ext: ChatImageExt }> {
  const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' });
  try {
    const { width, height } = fitLongEdge(bitmap.width, bitmap.height);
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const ctx = canvas.getContext('2d');
    if (!ctx) throw new Error(CHAT_IMAGE_ERR_UPLOAD);
    ctx.drawImage(bitmap, 0, 0, width, height);
    const want: ChatImageMime = isChatImageMime(mime) ? mime : 'image/jpeg';
    let blob: Blob;
    try {
      blob = await canvasToBlob(canvas, want, 0.82);
    } catch {
      blob = await canvasToBlob(canvas, 'image/jpeg', 0.82);
    }
    const outMime = isChatImageMime(blob.type) ? blob.type : want;
    const ext = extForMime(outMime) ?? 'jpg';
    if (blob.size > CHAT_IMAGE_MAX_BYTES) {
      throw new Error(CHAT_IMAGE_ERR_SIZE);
    }
    return { blob, mime: outMime, ext };
  } finally {
    bitmap.close();
  }
}

export type ChatUploadClient = {
  storage: {
    from: (bucket: string) => {
      upload: (
        path: string,
        file: Blob,
        options?: { contentType?: string; upsert?: boolean },
      ) => Promise<{ error: { message: string } | null }>;
      createSignedUrl: (
        path: string,
        expiresIn: number,
      ) => Promise<{ data: { signedUrl: string } | null; error: { message: string } | null }>;
    };
  };
};

export function chatImageObjectPath(tripId: string, ext: string): string {
  return `${tripId.toLowerCase()}/${crypto.randomUUID()}.${ext}`;
}

export async function uploadChatImage(
  client: ChatUploadClient,
  args: {
    tripId: string;
    blob: Blob;
    contentType: string;
    ext: string;
    onProgress?: (pct: number) => void;
  },
): Promise<string> {
  const path = chatImageObjectPath(args.tripId, args.ext);
  args.onProgress?.(20);
  const { error } = await client.storage.from(CHAT_IMAGE_BUCKET).upload(path, args.blob, {
    contentType: args.contentType,
    upsert: false,
  });
  if (error) throw new Error(thaiChatImageError(error));
  args.onProgress?.(100);
  return path;
}

/** Direct blob/data/app-asset srcs are demo-only. Live always signs storage paths. */
export function isDirectImageSrc(path: string, demo = false): boolean {
  if (!demo) return false;
  return path.startsWith('blob:') || path.startsWith('data:') || path.startsWith('/');
}

export function signedUrlRefreshMs(ttlSec = CHAT_IMAGE_SIGNED_TTL_SEC): number {
  return Math.floor(ttlSec * 1000 * 0.75);
}

function errText(err: unknown): string {
  if (typeof err === 'string') return err;
  if (err instanceof Error) return err.message;
  if (err && typeof err === 'object' && 'message' in err) {
    const message = (err as { message: unknown }).message;
    return typeof message === 'string' ? message : '';
  }
  return '';
}

export function thaiChatImageError(err: unknown): string {
  const raw = errText(err);
  if (THAI_CHAT_IMAGE_ERRORS.has(raw)) return raw;
  if (/carpool_chat_image_cap/.test(raw)) return CHAT_IMAGE_ERR_CAP;
  if (/carpool_chat_closed/.test(raw)) return CHAT_IMAGE_ERR_CLOSED;
  return CHAT_IMAGE_ERR_UPLOAD;
}

export async function createChatImageSignedUrl(
  client: ChatUploadClient,
  path: string,
  ttlSec = CHAT_IMAGE_SIGNED_TTL_SEC,
): Promise<string | null> {
  const { data, error } = await client.storage
    .from(CHAT_IMAGE_BUCKET)
    .createSignedUrl(path, ttlSec);
  if (error || !data?.signedUrl) return null;
  return data.signedUrl;
}

type CacheEntry = { url: string; at: number };
const signedUrlCache = new Map<string, CacheEntry>();
const signedUrlInflight = new Map<string, Promise<string | null>>();

export function resetChatImageUrlCache(): void {
  signedUrlCache.clear();
  signedUrlInflight.clear();
}

export async function signChatImageWithCache(
  client: ChatUploadClient,
  path: string,
  opts: { force?: boolean; now?: number } = {},
): Promise<string | null> {
  const now = opts.now ?? Date.now();
  const hit = signedUrlCache.get(path);
  if (!opts.force && hit && now - hit.at < signedUrlRefreshMs()) return hit.url;
  let pending = opts.force ? undefined : signedUrlInflight.get(path);
  if (!pending) {
    pending = createChatImageSignedUrl(client, path).then(
      (url) => {
        signedUrlInflight.delete(path);
        if (url) signedUrlCache.set(path, { url, at: Date.now() });
        else signedUrlCache.delete(path);
        return url;
      },
      (err: unknown) => {
        signedUrlInflight.delete(path);
        signedUrlCache.delete(path);
        throw err;
      },
    );
    signedUrlInflight.set(path, pending);
  }
  return pending;
}

export function useChatImageUrl(
  path: string,
  demo: boolean,
): { src: string | null; failed: boolean; retry: () => void } {
  const [src, setSrc] = useState<string | null>(() =>
    isDirectImageSrc(path, demo) ? path : null,
  );
  const [failed, setFailed] = useState(false);

  const load = useCallback(
    async (force: boolean) => {
      if (isDirectImageSrc(path, demo)) {
        setSrc(path);
        setFailed(false);
        return;
      }
      const supabase = getSupabase();
      if (!supabase) {
        setSrc(null);
        setFailed(true);
        return;
      }
      const url = await signChatImageWithCache(supabase, path, { force });
      if (url) {
        setSrc(url);
        setFailed(false);
      } else {
        setSrc(null);
        setFailed(true);
      }
    },
    [path, demo],
  );

  useEffect(() => {
    void load(false);
    if (isDirectImageSrc(path, demo)) return;
    const id = window.setInterval(() => void load(false), signedUrlRefreshMs());
    return () => window.clearInterval(id);
  }, [load, path, demo]);

  return { src, failed, retry: () => void load(true) };
}
