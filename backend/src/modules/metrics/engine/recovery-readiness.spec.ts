import { describe, expect, it } from 'vitest';
import {
  computeReadiness,
  computeRecoveryHours,
  medianNumber,
} from './recovery-readiness';

describe('recovery-readiness', () => {
  it('computes recovery hours with sleep modulation and linear decay', () => {
    // Load=80, Z4+Z5=20m, Drift=7% (+3h penalty) -> 6 + 28 + 5 + 3 = 42h
    const base = computeRecoveryHours({
      load: 80,
      z4PlusZ5Min: 20,
      hrDriftPct: 7,
    });
    expect(base).toBe(42);

    // Sleep >= 80 reduces by 10% -> 37.8h
    const goodSleep = computeRecoveryHours({
      load: 80,
      z4PlusZ5Min: 20,
      hrDriftPct: 7,
      nextDaySleepScore: 85,
    });
    expect(goodSleep).toBeCloseTo(37.8, 1);

    // Sleep < 60 adds 15% -> 48.3h, then decay 12h -> 36.3h
    const poorSleepDecayed = computeRecoveryHours({
      load: 80,
      z4PlusZ5Min: 20,
      hrDriftPct: 7,
      nextDaySleepScore: 52,
      hoursElapsed: 12,
    });
    expect(poorSleepDecayed).toBeCloseTo(36.3, 1);

    // Capped at 72h and floors at 0
    expect(
      computeRecoveryHours({ load: 300, z4PlusZ5Min: 60, hrDriftPct: 12 }),
    ).toBe(72);
    expect(
      computeRecoveryHours({ load: 30, z4PlusZ5Min: 0, hoursElapsed: 40 }),
    ).toBe(0);
  });

  it('computes composite readiness score (40/30/30) and fallback weight redistribution', () => {
    expect(medianNumber([])).toBeNull();
    expect(medianNumber([50, 52, 54, 60])).toBe(53);

    const full = computeReadiness({
      tsb: 5, // S_tsb = 58
      sleepScore: 86, // S_sleep = 86
      rhrToday: 52, // baseline = 52 -> S_rhr = 85
      rhr14DayHistory: [51, 52, 53, 52],
    });
    // 58*0.4 + 86*0.3 + 85*0.3 = 23.2 + 25.8 + 25.5 = 74.5 -> round = 75 -> optimal
    expect(full.usedFallbackWeights).toBe(false);
    expect(full.score).toBe(75);
    expect(full.status).toBe('optimal');

    // Missing wellness + high recovery penalty (> 24h)
    const fallback = computeReadiness({
      tsb: -5, // S_tsb = 42
      currentRecoveryHours: 40, // penalty = (40-24)*0.75 = 12 -> score = 30
    });
    expect(fallback.usedFallbackWeights).toBe(true);
    expect(fallback.score).toBe(30);
    expect(fallback.status).toBe('perlu_pulih');
  });
});
