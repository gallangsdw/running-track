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
});
