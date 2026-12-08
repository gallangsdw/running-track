import { NestFastifyApplication } from '@nestjs/platform-fastify';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from './bootstrap';

describe('Bootstrap Fastify JSON body parser', () => {
  let app: NestFastifyApplication;

  beforeAll(async () => {
    app = await createApp();
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('allows DELETE /api/v1/plan/current with Content-Type: application/json and empty body', async () => {
    const res = await app.getHttpAdapter().getInstance().inject({
      method: 'DELETE',
      url: '/api/v1/plan/current',
      headers: {
        'content-type': 'application/json',
      },
    });

    // Lolos dari Fastify JSON parser dan mencapai JwtAuthGuard (401), bukan 400 FST_ERR_CTP_EMPTY_JSON_BODY
    expect(res.statusCode).toBe(401);
  });

  it('allows POST /api/v1/plan/pause/end with Content-Type: application/json and empty body', async () => {
    const res = await app.getHttpAdapter().getInstance().inject({
      method: 'POST',
      url: '/api/v1/plan/pause/end',
      headers: {
        'content-type': 'application/json',
      },
    });

    expect(res.statusCode).toBe(401);
  });

  it('rejects malformed JSON body with HTTP 400', async () => {
    const res = await app.getHttpAdapter().getInstance().inject({
      method: 'POST',
      url: '/api/v1/auth/login',
      headers: {
        'content-type': 'application/json',
      },
      payload: '{invalid',
    });

    expect(res.statusCode).toBe(400);
  });
});
