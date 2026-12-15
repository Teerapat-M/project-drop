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
  bearerMatches,
  CHAT_IMAGE_CLEANUP_PATH,
  CHAT_IMAGE_CLEANUP_RATE_MAX,
  mountCarpoolChatImageCleanup,
  resetChatImageCleanupRateLimit,
  runChatImageCleanup,
} from './chatImages';

describe('carpool chat image cleanup', () => {
  const prev = process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET;

  afterEach(() => {
    if (prev === undefined) delete process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET;
    else process.env.CARPOOL_CHAT_IMAGE_CRON_SECRET = prev;
    resetChatImageCleanupRateLimit();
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

  it('compares bearer secrets with equal-length digests', () => {
    expect(bearerMatches('Bearer cron-secret', 'cron-secret')).toBe(true);
    expect(bearerMatches('Bearer nope', 'cron-secret')).toBe(false);
    expect(bearerMatches('', 'cron-secret')).toBe(false);
  });

  it('re-checks orphans before Storage API delete and skips empty', async () => {
    const removed: string[][] = [];
    const result = await runChatImageCleanup({
      listOrphans: async () => ['trip/a.jpg', 'gone/b.png', 'live/c.jpg'],
      stillOrphan: async (name) => name !== 'live/c.jpg',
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

    const raced = await runChatImageCleanup({
      listOrphans: async () => ['now-referenced.jpg'],
      stillOrphan: async () => false,
      remove: async () => {
        throw new Error('should not remove');
      },
    });
    expect(raced.removed).toBe(0);

    const empty = await runChatImageCleanup({
      listOrphans: async () => [],
      stillOrphan: async () => true,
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
      stillOrphan: async () => true,
      remove: async (names) => names.length,
    });
    const res = await request(app)
      .post(CHAT_IMAGE_CLEANUP_PATH)
      .set('Authorization', 'Bearer cron-secret');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ removed: 1 });
  });

  it('returns 429 after a few calls in the same minute', async () => {
    const app = express();
    app.use(express.json());
    mountCarpoolChatImageCleanup(app, {
      secret: 'cron-secret',
      listOrphans: async () => [],
      stillOrphan: async () => true,
      remove: async () => 0,
    });
    for (let i = 0; i < CHAT_IMAGE_CLEANUP_RATE_MAX; i += 1) {
      const res = await request(app)
        .post(CHAT_IMAGE_CLEANUP_PATH)
        .set('Authorization', 'Bearer cron-secret');
      expect(res.status).toBe(200);
    }
    const limited = await request(app)
      .post(CHAT_IMAGE_CLEANUP_PATH)
      .set('Authorization', 'Bearer cron-secret');
    expect(limited.status).toBe(429);
  });
});
