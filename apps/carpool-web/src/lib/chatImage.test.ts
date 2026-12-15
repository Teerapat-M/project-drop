import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  CHAT_IMAGE_BUCKET,
  CHAT_IMAGE_ERR_CAP,
  CHAT_IMAGE_ERR_CLOSED,
  CHAT_IMAGE_ERR_SIZE,
  CHAT_IMAGE_ERR_TYPE,
  CHAT_IMAGE_ERR_UPLOAD,
  CHAT_IMAGE_MAX_BYTES,
  CHAT_IMAGE_SIGNED_TTL_SEC,
  chatImageObjectPath,
  createChatImageSignedUrl,
  extForMime,
  fitLongEdge,
  isDirectImageSrc,
  matchesMagic,
  resetChatImageUrlCache,
  resizeChatImage,
  signChatImageWithCache,
  signedUrlRefreshMs,
  thaiChatImageError,
  uploadChatImage,
  useChatImageUrl,
  validateChatImage,
  type ChatUploadClient,
} from './chatImage';

const getSupabase = vi.hoisted(() => vi.fn(() => null as ChatUploadClient | null));
vi.mock('../supabase', () => ({ getSupabase }));

function bytesFile(bytes: number[], name: string, type: string, size?: number): File {
  const buf = new Uint8Array(bytes);
  const file = new File([buf], name, { type });
  if (size != null) Object.defineProperty(file, 'size', { value: size });
  return file;
}

const JPEG_HEAD = [0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0, 0, 0, 0, 0];
const PNG_HEAD = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0];
const WEBP_HEAD = [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50];
const GIF_HEAD = [0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0, 0, 0, 0, 0, 0];

describe('validateChatImage', () => {
  it('accepts jpeg/png/webp whose magic matches the MIME', async () => {
    expect(await validateChatImage(bytesFile(JPEG_HEAD, 'a.jpg', 'image/jpeg'))).toEqual({
      ok: true,
    });
    expect(await validateChatImage(bytesFile(PNG_HEAD, 'a.png', 'image/png'))).toEqual({ ok: true });
    expect(await validateChatImage(bytesFile(WEBP_HEAD, 'a.webp', 'image/webp'))).toEqual({
      ok: true,
    });
  });

  it('rejects a disallowed MIME even with image bytes', async () => {
    const got = await validateChatImage(bytesFile(GIF_HEAD, 'a.gif', 'image/gif'));
    expect(got).toEqual({ ok: false, error: CHAT_IMAGE_ERR_TYPE });
  });

  it('rejects jpeg MIME whose magic is not jpeg', async () => {
    const got = await validateChatImage(bytesFile(PNG_HEAD, 'a.jpg', 'image/jpeg'));
    expect(got).toEqual({ ok: false, error: CHAT_IMAGE_ERR_TYPE });
  });

  it('rejects files over 5 MB', async () => {
    const got = await validateChatImage(
      bytesFile(JPEG_HEAD, 'big.jpg', 'image/jpeg', CHAT_IMAGE_MAX_BYTES + 1),
    );
    expect(got).toEqual({ ok: false, error: CHAT_IMAGE_ERR_SIZE });
  });

  it('matchesMagic is false for unknown mime', async () => {
    expect(await matchesMagic(bytesFile(JPEG_HEAD, 'a.bin', 'application/octet-stream'), 'application/octet-stream')).toBe(
      false,
    );
  });
});

describe('fitLongEdge / ext', () => {
  it('leaves images at or under 1600px alone', () => {
    expect(fitLongEdge(1600, 900)).toEqual({ width: 1600, height: 900 });
    expect(fitLongEdge(800, 600)).toEqual({ width: 800, height: 600 });
  });

  it('scales the long edge to 1600 and keeps aspect', () => {
    expect(fitLongEdge(3200, 1600)).toEqual({ width: 1600, height: 800 });
    expect(fitLongEdge(1200, 2400)).toEqual({ width: 800, height: 1600 });
  });

  it('maps mime to extension', () => {
    expect(extForMime('image/jpeg')).toBe('jpg');
    expect(extForMime('image/png')).toBe('png');
    expect(extForMime('image/webp')).toBe('webp');
    expect(extForMime('image/gif')).toBeNull();
  });

  it('treats blob/data/app paths as direct srcs only in demo mode', () => {
    expect(isDirectImageSrc('blob:http://localhost/1')).toBe(false);
    expect(isDirectImageSrc('/assets/x.png')).toBe(false);
    expect(isDirectImageSrc('blob:http://localhost/1', true)).toBe(true);
    expect(isDirectImageSrc('data:image/png;base64,xx', true)).toBe(true);
    expect(isDirectImageSrc('/assets/x.png', true)).toBe(true);
    expect(isDirectImageSrc('aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee/x.jpg', true)).toBe(false);
  });

  it('maps unknown errors to Thai, never raw English', () => {
    expect(thaiChatImageError(new Error('new row violates row-level security'))).toBe(
      CHAT_IMAGE_ERR_UPLOAD,
    );
    expect(thaiChatImageError(new Error(CHAT_IMAGE_ERR_SIZE))).toBe(CHAT_IMAGE_ERR_SIZE);
    expect(thaiChatImageError('boom')).toBe(CHAT_IMAGE_ERR_UPLOAD);
  });

  it('maps cap and closed-trip DB raises to specific Thai', () => {
    expect(thaiChatImageError(new Error('carpool_chat_image_cap'))).toBe(CHAT_IMAGE_ERR_CAP);
    expect(thaiChatImageError({ message: 'P0001: carpool_chat_closed' })).toBe(
      CHAT_IMAGE_ERR_CLOSED,
    );
    expect(thaiChatImageError(CHAT_IMAGE_ERR_CAP)).toBe(CHAT_IMAGE_ERR_CAP);
  });

  it('builds <trip_id>/<uuid>.ext lowercase', () => {
    const path = chatImageObjectPath('AA-BB', 'jpg');
    expect(path.startsWith('aa-bb/')).toBe(true);
    expect(path.endsWith('.jpg')).toBe(true);
  });

  it('refreshes signed URLs at 75% of TTL', () => {
    expect(signedUrlRefreshMs(CHAT_IMAGE_SIGNED_TTL_SEC)).toBe(90_000);
  });
});

describe('resizeChatImage', () => {
  const origToBlob = HTMLCanvasElement.prototype.toBlob;

  afterEach(() => {
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
    HTMLCanvasElement.prototype.toBlob = origToBlob;
  });

  it('re-encodes via canvas, scales the long edge, keeps jpeg', async () => {
    const drawImage = vi.fn();
    const close = vi.fn();
    vi.stubGlobal(
      'createImageBitmap',
      vi.fn(async () => ({ width: 3200, height: 1600, close })),
    );
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage,
    } as unknown as CanvasRenderingContext2D);
    HTMLCanvasElement.prototype.toBlob = function (cb, type) {
      expect(this.width).toBe(1600);
      expect(this.height).toBe(800);
      cb(new Blob([new Uint8Array(JPEG_HEAD)], { type: type || 'image/jpeg' }));
    };

    const out = await resizeChatImage(bytesFile(JPEG_HEAD, 'a.jpg', 'image/jpeg'), 'image/jpeg');
    expect(out.mime).toBe('image/jpeg');
    expect(out.ext).toBe('jpg');
    expect(drawImage).toHaveBeenCalled();
    expect(close).toHaveBeenCalled();
  });

  it('falls back to jpeg when the original mime cannot encode', async () => {
    vi.stubGlobal(
      'createImageBitmap',
      vi.fn(async () => ({ width: 100, height: 100, close: vi.fn() })),
    );
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage: vi.fn(),
    } as unknown as CanvasRenderingContext2D);
    HTMLCanvasElement.prototype.toBlob = function (cb, type) {
      if (type === 'image/webp') cb(null);
      else cb(new Blob([new Uint8Array(JPEG_HEAD)], { type: 'image/jpeg' }));
    };

    const out = await resizeChatImage(bytesFile(WEBP_HEAD, 'a.webp', 'image/webp'), 'image/webp');
    expect(out.mime).toBe('image/jpeg');
    expect(out.ext).toBe('jpg');
  });
});

describe('uploadChatImage / signed URLs', () => {
  afterEach(() => {
    resetChatImageUrlCache();
    getSupabase.mockReturnValue(null);
  });

  it('uploads to the private bucket with progress and returns the object path', async () => {
    const progress: number[] = [];
    const upload = vi.fn().mockResolvedValue({ error: null });
    const client: ChatUploadClient = {
      storage: {
        from: (bucket) => {
          expect(bucket).toBe(CHAT_IMAGE_BUCKET);
          return {
            upload,
            createSignedUrl: vi.fn(),
          };
        },
      },
    };
    const blob = new Blob([new Uint8Array(JPEG_HEAD)], { type: 'image/jpeg' });
    const path = await uploadChatImage(client, {
      tripId: '11111111-1111-1111-1111-111111111111',
      blob,
      contentType: 'image/jpeg',
      ext: 'jpg',
      onProgress: (n) => progress.push(n),
    });
    expect(path).toMatch(
      /^11111111-1111-1111-1111-111111111111\/[0-9a-f-]{36}\.jpg$/,
    );
    expect(upload).toHaveBeenCalledWith(
      path,
      blob,
      { contentType: 'image/jpeg', upsert: false },
    );
    expect(progress[0]).toBe(20);
    expect(progress.at(-1)).toBe(100);
  });

  it('maps a storage error to the Thai upload message', async () => {
    const client: ChatUploadClient = {
      storage: {
        from: () => ({
          upload: vi.fn().mockResolvedValue({ error: { message: 'boom' } }),
          createSignedUrl: vi.fn(),
        }),
      },
    };
    await expect(
      uploadChatImage(client, {
        tripId: '11111111-1111-1111-1111-111111111111',
        blob: new Blob([new Uint8Array(1)]),
        contentType: 'image/jpeg',
        ext: 'jpg',
      }),
    ).rejects.toThrow(CHAT_IMAGE_ERR_UPLOAD);
  });

  it('maps storage cap and closed-trip errors to specific Thai', async () => {
    const cap: ChatUploadClient = {
      storage: {
        from: () => ({
          upload: vi.fn().mockResolvedValue({
            error: { message: 'new row violates policy: carpool_chat_image_cap' },
          }),
          createSignedUrl: vi.fn(),
        }),
      },
    };
    await expect(
      uploadChatImage(cap, {
        tripId: '11111111-1111-1111-1111-111111111111',
        blob: new Blob([new Uint8Array(1)]),
        contentType: 'image/jpeg',
        ext: 'jpg',
      }),
    ).rejects.toThrow(CHAT_IMAGE_ERR_CAP);

    const closed: ChatUploadClient = {
      storage: {
        from: () => ({
          upload: vi.fn().mockResolvedValue({
            error: { message: 'carpool_chat_closed' },
          }),
          createSignedUrl: vi.fn(),
        }),
      },
    };
    await expect(
      uploadChatImage(closed, {
        tripId: '11111111-1111-1111-1111-111111111111',
        blob: new Blob([new Uint8Array(1)]),
        contentType: 'image/jpeg',
        ext: 'jpg',
      }),
    ).rejects.toThrow(CHAT_IMAGE_ERR_CLOSED);
  });

  it('createSignedUrl uses the private bucket and a short TTL', async () => {
    const createSignedUrl = vi.fn().mockResolvedValue({
      data: { signedUrl: 'https://example.supabase.co/sign/x?token=1' },
      error: null,
    });
    const client: ChatUploadClient = {
      storage: {
        from: (bucket) => {
          expect(bucket).toBe(CHAT_IMAGE_BUCKET);
          return { upload: vi.fn(), createSignedUrl };
        },
      },
    };
    const signed = await createChatImageSignedUrl(
      client,
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg',
    );
    expect(signed).toBe('https://example.supabase.co/sign/x?token=1');
    expect(createSignedUrl).toHaveBeenCalledWith(
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg',
      CHAT_IMAGE_SIGNED_TTL_SEC,
    );
  });

  it('shares one signed-URL cache per path', async () => {
    resetChatImageUrlCache();
    const createSignedUrl = vi.fn().mockResolvedValue({
      data: { signedUrl: 'https://example.supabase.co/sign/shared' },
      error: null,
    });
    const client: ChatUploadClient = {
      storage: { from: () => ({ upload: vi.fn(), createSignedUrl }) },
    };
    const path =
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg';
    const [a, b] = await Promise.all([
      signChatImageWithCache(client, path),
      signChatImageWithCache(client, path),
    ]);
    expect(a).toBe('https://example.supabase.co/sign/shared');
    expect(b).toBe(a);
    expect(createSignedUrl).toHaveBeenCalledTimes(1);
    expect(await signChatImageWithCache(client, path)).toBe(a);
    expect(createSignedUrl).toHaveBeenCalledTimes(1);
  });

  it('useChatImageUrl retries after a failed sign and uses demo srcs without signing', async () => {
    resetChatImageUrlCache();
    const createSignedUrl = vi
      .fn()
      .mockResolvedValueOnce({ data: null, error: { message: 'nope' } })
      .mockResolvedValueOnce({
        data: { signedUrl: 'https://example.supabase.co/sign/retry' },
        error: null,
      });
    getSupabase.mockReturnValue({
      storage: { from: () => ({ upload: vi.fn(), createSignedUrl }) },
    });
    const path =
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg';
    const { result } = renderHook(() => useChatImageUrl(path, false));
    await waitFor(() => expect(result.current.failed).toBe(true));
    expect(result.current.src).toBeNull();
    await act(async () => {
      result.current.retry();
    });
    await waitFor(() => expect(result.current.src).toBe('https://example.supabase.co/sign/retry'));
    expect(result.current.failed).toBe(false);

    const demo = renderHook(() => useChatImageUrl('/assets/x.png', true));
    expect(demo.result.current.src).toBe('/assets/x.png');
    expect(demo.result.current.failed).toBe(false);
  });

  it('clears the inflight cache when createSignedUrl throws so retry signs again', async () => {
    resetChatImageUrlCache();
    const createSignedUrl = vi
      .fn()
      .mockRejectedValueOnce(new Error('network'))
      .mockResolvedValueOnce({
        data: { signedUrl: 'https://example.supabase.co/sign/after-throw' },
        error: null,
      });
    const client: ChatUploadClient = {
      storage: { from: () => ({ upload: vi.fn(), createSignedUrl }) },
    };
    const path =
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg';
    await expect(signChatImageWithCache(client, path)).rejects.toThrow('network');
    expect(await signChatImageWithCache(client, path)).toBe(
      'https://example.supabase.co/sign/after-throw',
    );
    expect(createSignedUrl).toHaveBeenCalledTimes(2);
  });

  it('returns null when signing fails (never a public URL)', async () => {
    const client: ChatUploadClient = {
      storage: {
        from: () => ({
          upload: vi.fn(),
          createSignedUrl: vi.fn().mockResolvedValue({
            data: null,
            error: { message: 'nope' },
          }),
        }),
      },
    };
    expect(
      await createChatImageSignedUrl(client, '11111111-1111-1111-1111-111111111111/x.jpg'),
    ).toBeNull();
  });
});
