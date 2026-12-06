import { describe, expect, it } from 'vitest';
import {
  computeDailySuggestion,
  resolveWeeklyTargetDistanceM,
} from './free-mode';
import { resolveZoneBoundaries } from './zones';

const DEFAULT_BOUNDARIES = resolveZoneBoundaries({
  zoneModel: 'threshold_pace',
  thresholdPaceSec: 300,
});

describe('free-mode helpers (TRD §4.5)', () => {
  it('resolves weeklyTargetDistanceM from user setting or 4-week ISO rounded average', () => {
    expect(
      resolveWeeklyTargetDistanceM({
        userWeeklyTargetDistanceM: 32400,
        completedIsoWeekDistancesM: [20000, 22000],
      }),
    ).toEqual({ weeklyTargetDistanceM: 32400, weeklyTargetSource: 'user' });

    // Fewer than 2 completed ISO weeks -> default 20000 m auto
    expect(
      resolveWeeklyTargetDistanceM({
        userWeeklyTargetDistanceM: null,
        completedIsoWeekDistancesM: [18000],
      }),
    ).toEqual({ weeklyTargetDistanceM: 20000, weeklyTargetSource: 'auto' });

    // Average 28000 -> rounds to 30000
    expect(
      resolveWeeklyTargetDistanceM({
        userWeeklyTargetDistanceM: null,
        completedIsoWeekDistancesM: [26000, 29000, 28000, 29000],
      }),
    ).toEqual({ weeklyTargetDistanceM: 30000, weeklyTargetSource: 'auto' });

    // Very small average -> clamped to min 15000 m
    expect(
      resolveWeeklyTargetDistanceM({
        completedIsoWeekDistancesM: [5000, 8000],
      }),
    ).toEqual({ weeklyTargetDistanceM: 15000, weeklyTargetSource: 'auto' });
  });

  it('suggests rest when recoveryHours >= 24, readiness < 50, or tsb < -20', () => {
    const restByRecovery = computeDailySuggestion({
      recoveryHours: 26,
      readinessScore: 80,
      readinessStatus: 'optimal',
      tsb: 2,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: false,
      isWeekendWib: false,
      hasLongRunThisIsoWeek: false,
      weeklyDistanceM: 10000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 4,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(restByRecovery.type).toBe('rest');
    expect(restByRecovery.title).toContain('Istirahat');
    expect(restByRecovery.reason).toContain('26 jam');

    const restByTsb = computeDailySuggestion({
      recoveryHours: 4,
      readinessScore: 45,
      readinessStatus: 'perlu_pulih',
      tsb: -22,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: false,
      isWeekendWib: false,
      hasLongRunThisIsoWeek: false,
      weeklyDistanceM: 10000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 4,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(restByTsb.type).toBe('rest');
    expect(restByTsb.reason).toContain('readiness 45');
    expect(restByTsb.reason).toContain('TSB -22');
  });

  it('suggests recovery when recoveryHours in 12..23 or recent hard run in 36h', () => {
    const rec = computeDailySuggestion({
      recoveryHours: 16,
      readinessScore: 70,
      readinessStatus: 'cukup',
      tsb: -4,
      hasHardRunInLast36h: true,
      hasHighIntensityInLast48h: true,
      isWeekendWib: true,
      hasLongRunThisIsoWeek: false,
      weeklyDistanceM: 10000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 2,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(rec.type).toBe('recovery');
    expect(rec.targetZone).toBe('Z1–Z2');
    expect(rec.distanceRangeKm).toEqual([4, 5]);
    expect(rec.paceMinSec).toBeLessThanOrEqual(rec.paceMaxSec!);
  });

  it('suggests threshold when readiness optimal, rested (<8h), no 48h high intensity, and >=6km left', () => {
    const thr = computeDailySuggestion({
      recoveryHours: 3,
      readinessScore: 84,
      readinessStatus: 'optimal',
      tsb: 5,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: false,
      isWeekendWib: true,
      hasLongRunThisIsoWeek: false,
      weeklyDistanceM: 12000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 3,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(thr.type).toBe('threshold');
    expect(thr.targetZone).toBe('Z4');
    expect(thr.distanceRangeKm).toEqual([7, 9]);
  });

  it('suggests long run on weekend when ready and no Long Run logged this week', () => {
    const longRun = computeDailySuggestion({
      recoveryHours: 6,
      readinessScore: 68,
      readinessStatus: 'cukup',
      tsb: 0,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: false,
      isWeekendWib: true,
      hasLongRunThisIsoWeek: false,
      weeklyDistanceM: 20000,
      weeklyTargetDistanceM: 40000,
      remainingDaysInIsoWeek: 2,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(longRun.type).toBe('long');
    expect(longRun.targetZone).toBe('Z2');
    expect(longRun.distanceRangeKm).toEqual([10, 14]);
  });

  it('falls back to easy run clamped to 6-8km when target >= 20km and remaining >= 6km, or 5-8km otherwise', () => {
    const easy68 = computeDailySuggestion({
      recoveryHours: 4,
      readinessScore: 65,
      readinessStatus: 'cukup',
      tsb: 2,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: true,
      isWeekendWib: false,
      hasLongRunThisIsoWeek: true,
      weeklyDistanceM: 10000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 3,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(easy68.type).toBe('easy');
    expect(easy68.targetZone).toBe('Z2');
    expect(easy68.distanceRangeKm).toEqual([6, 8]);

    const easy57 = computeDailySuggestion({
      recoveryHours: 4,
      readinessScore: 65,
      readinessStatus: 'cukup',
      tsb: 2,
      hasHardRunInLast36h: false,
      hasHighIntensityInLast48h: true,
      isWeekendWib: false,
      hasLongRunThisIsoWeek: true,
      weeklyDistanceM: 22000,
      weeklyTargetDistanceM: 25000,
      remainingDaysInIsoWeek: 3,
      boundaries: DEFAULT_BOUNDARIES,
    });
    expect(easy57.type).toBe('easy');
    expect(easy57.distanceRangeKm).toEqual([5, 7]);
  });
});
