import { describe, expect, it } from 'vitest';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  it('mengembalikan status ok dan metadata layanan', () => {
    const controller = new HealthController();
    const res = controller.getHealth();

    expect(res.status).toBe('ok');
    expect(res.service).toBe('running-track-backend');
    expect(res.version).toBe('0.1.0');
    expect(() => new Date(res.timestamp).toISOString()).not.toThrow();
  });
});
