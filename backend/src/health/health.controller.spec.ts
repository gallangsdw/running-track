import { describe, expect, it } from 'vitest';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  it('mengembalikan status ok, readiness storage, dan metadata layanan', () => {
    const controller = new HealthController();
    const res = controller.getHealth();

    expect(res.status).toBe('ok');
    expect(res.service).toBe('running-track-backend');
    expect(res.version).toBe('0.1.0');
    expect(res.uptimeSec).toBeGreaterThanOrEqual(0);
    expect(['r2', 'local']).toContain(res.streamStorage);
    expect(() => new Date(res.timestamp).toISOString()).not.toThrow();
  });

  it('melaporkan streamStorage r2 ketika env S3-compatible terisi', () => {
    const prevEndpoint = process.env.R2_ENDPOINT;
    const prevKey = process.env.R2_ACCESS_KEY_ID;
    const prevSecret = process.env.R2_SECRET_ACCESS_KEY;

    try {
      process.env.R2_ENDPOINT = 'https://projref.storage.supabase.co/storage/v1/s3';
      process.env.R2_ACCESS_KEY_ID = 'test-key';
      process.env.R2_SECRET_ACCESS_KEY = 'test-secret';

      const controller = new HealthController();
      expect(controller.getHealth().streamStorage).toBe('r2');
    } finally {
      if (prevEndpoint === undefined) delete process.env.R2_ENDPOINT;
      else process.env.R2_ENDPOINT = prevEndpoint;
      if (prevKey === undefined) delete process.env.R2_ACCESS_KEY_ID;
      else process.env.R2_ACCESS_KEY_ID = prevKey;
      if (prevSecret === undefined) delete process.env.R2_SECRET_ACCESS_KEY;
      else process.env.R2_SECRET_ACCESS_KEY = prevSecret;
    }
  });
});
