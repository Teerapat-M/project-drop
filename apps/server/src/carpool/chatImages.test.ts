import { afterEach, describe, expect, it, jest } from '@jest/globals';
import express from 'express';
import request from 'supertest';

jest.mock('jose', () => ({
  jwtVerify: jest.fn(),
  decodeProtectedHeader: jest.fn(),
  createRemoteJWKSet: jest.fn(() => jest.fn()),
}));

import { createApp } from '../app';
import {
  CHAT_IMAGE_CLEANUP_PATH,
  mountCarpoolChatImageCleanup,
  runChatImageCleanup,
} from './chatImages';

describe('carpool chat image cleanup', () => {
  const prev = process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET;

  afterEach(() => {
    if (prev === undefined) delete process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET;
    else process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET = prev;
  });

  it('returns 503 when the cron secret is not configured', async () => {
    delete process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET;
    const res = await request(createApp()).post(CHAT_IMAGE_CLEANUP_PATH);
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ error: 'cleanup not configured' });
  });

  it('returns 401 when the bearer token does not match', async () => {
    process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET = 'cron-secret';
    const res = await request(createApp())
      .post(CHAT_IMAGE_CLEANUP_PATH)
      .set('Authorization', 'Bearer nope');
    expect(res.status).toBe(401);
  });

  it('removes listed orphans via the Storage API and skips remove when empty', async () => {
    const removed: string[][] = [];
    const result = await runChatImageCleanup({
      listOrphans: async () => ['trip/a.jpg', 'gone/b.png'],
      remove: async (names) => {
        removed.push(names);
        return names.length;
      },
    });
    expect(result).toEqual({
      removed: 2,
      names: ['trip/a.jpg', 'gone/b.png'],
    });
    expect(removed).toEqual([['trip/a.jpg', 'gone/b.png']]);

    const empty = await runChatImageCleanup({
      listOrphans: async () => [],
      remove: async () => {
        throw new Error('should not remove');
      },
    });
    expect(empty.removed).toBe(0);
  });

  it('POST with a matching secret runs cleanup and returns the count', async () => {
    const app = express();
    app.use(express.json());
    mountCarpoolChatImageCleanup(app, {
      secret: 'cron-secret',
      listOrphans: async () => ['x.jpg'],
      remove: async (names) => names.length,
    });
    const res = await request(app)
      .post(CHAT_IMAGE_CLEANUP_PATH)
      .set('Authorization', 'Bearer cron-secret');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ removed: 1 });
  });
});
