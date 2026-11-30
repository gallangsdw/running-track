import { describe, expect, it } from 'vitest';
import {
  computeHrTssAndTrimp,
  computeRtss,
  getTrimpFactorK,
} from './training-load';

describe('training-load', () => {
  it('calculates rTSS = 100 for 1 hour at threshold pace (IF = 1.0)', () => {
    const res = computeRtss(3600, 4.0, 4.0);
    expect(res.intensityFactor).toBe(1);
    expect(res.rtss).toBe(100);

    // 30 mins at 90% threshold -> IF = 0.9, rTSS = (1800/36) * 0.81 = 40.5
    const easy = computeRtss(1800, 3.6, 4.0);
    expect(easy.intensityFactor).toBe(0.9);
    expect(easy.rtss).toBe(40.5);
  });

  it('returns 0 rTSS for invalid inputs', () => {
    expect(computeRtss(0, 4.0, 4.0)).toEqual({ intensityFactor: 0, rtss: 0 });
    expect(computeRtss(1800, 0, 4.0)).toEqual({ intensityFactor: 0, rtss: 0 });
  });

  it('calculates Banister TRIMP and normalizes hrTSS = 100 for 1 hour at LTHR', () => {
    expect(getTrimpFactorK('male')).toBe(1.92);
    expect(getTrimpFactorK('female')).toBe(1.67);
    expect(getTrimpFactorK('neutral')).toBe(1.8);

    const hr = Array.from({ length: 3600 }, () => 170);
    const movingMask = Array.from({ length: 3600 }, () => true);

    const res = computeHrTssAndTrimp(hr, movingMask, {
      restingHr: 50,
      hrMax: 190,
      lthr: 170,
      sex: 'neutral',
    });

    expect(res).not.toBeNull();
    expect(res!.hrTss).toBeCloseTo(100, 1);
    expect(res!.trimp).toBeGreaterThan(100);
  });

  it('returns null hrTSS when HR stream is missing or HRR is invalid', () => {
    expect(
      computeHrTssAndTrimp([null, null], [true, true], {
        restingHr: 50,
        hrMax: 190,
        lthr: 170,
      }),
    ).toBeNull();

    expect(
      computeHrTssAndTrimp([150], [true], {
        restingHr: 175,
        hrMax: 190,
        lthr: 170,
      }),
    ).toBeNull();
  });
});
