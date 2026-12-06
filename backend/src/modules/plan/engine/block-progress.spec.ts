import { describe, expect, it } from 'vitest';
import {
  computeBlockProgress,
  computeEstimatedFinishSec,
} from './block-progress';

describe('block-progress & Riegel estimatedFinishSec (TRD §5.4)', () => {
  it('computes currentWeek, totalWeeks, and progressPct from sessions or elapsed days fallback', () => {
    expect(
      computeBlockProgress({
        blockStartDate: '2026-10-01',
        eventDate: '2026-11-26', // 56 days -> 8 weeks
        todayWibDate: '2026-10-22', // day 21 -> week 4
        totalNonRestSessions: 40,
        completedNonRestSessions: 18,
      }),
    ).toEqual({
      currentWeek: 4,
      totalWeeks: 8,
      progressPct: 45,
    });

    // Empty block fallback to day ratio + clamp
    expect(
      computeBlockProgress({
        blockStartDate: '2026-10-01',
        eventDate: '2026-10-15',
        todayWibDate: '2026-10-20',
        totalNonRestSessions: 0,
        completedNonRestSessions: 0,
      }),
    ).toEqual({
      currentWeek: 2,
      totalWeeks: 2,
      progressPct: 100,
    });
  });

  it('uses Priority 1 PB <= 90d (or <= 180d fallback) closest to eventDistanceM with Riegel rounding', () => {
    const now = new Date('2026-12-06T00:00:00Z');
    const daysAgo = (d: number) => new Date(now.getTime() - d * 86_400_000);

    // 10K PB 45:00 (2700s) 20 days ago projecting HM (21097.5m) -> 2700 * (21.0975/10)^1.06 ~= 5963 -> 6000s (100m)
    const hmEstimate = computeEstimatedFinishSec({
      eventDistanceM: 21097.5,
      recentPbs: [
        { distanceBucket: '10k', elapsedSec: 2700, achievedAt: daysAgo(20) },
        { distanceBucket: '5k', elapsedSec: 1250, achievedAt: daysAgo(15) },
      ],
      thresholdPaceSec: 290,
      recent30dNgpSecs: [340],
      now,
    });
    expect(hmEstimate).toBe(5940); // closest 60s multiple to 5955s

    // PB older than 90d but within 180d still used
    const fallback180 = computeEstimatedFinishSec({
      eventDistanceM: 5000,
      recentPbs: [
        { distanceBucket: '5k', elapsedSec: 1203, achievedAt: daysAgo(130) },
      ],
      now,
      recent30dNgpSecs: [],
    });
    expect(fallback180).toBe(1205); // < 10K rounds to 5s
  });

  it('applies k=1.07 for Marathon when 4w avg weekly distance < 45 km, and falls back to threshold / NGP / null', () => {
    const now = new Date('2026-12-06T00:00:00Z');

    // Priority 2: threshold_pace_sec -> Marathon low volume (k=1.07) vs high volume (k=1.06)
    const lowVolFm = computeEstimatedFinishSec({
      eventDistanceM: 42195,
      recentPbs: [],
      thresholdPaceSec: 300,
      recent30dNgpSecs: [],
      avgWeeklyDistance4wM: 32000,
      now,
    });
    const highVolFm = computeEstimatedFinishSec({
      eventDistanceM: 42195,
      recentPbs: [],
      thresholdPaceSec: 300,
      recent30dNgpSecs: [],
      avgWeeklyDistance4wM: 55000,
      now,
    });
    expect(lowVolFm).toBeGreaterThan(highVolFm!);
    expect(lowVolFm! % 60).toBe(0);

    // Priority 3: median 30d ngp_sec
    const fromNgp = computeEstimatedFinishSec({
      eventDistanceM: 10000,
      recentPbs: [],
      thresholdPaceSec: null,
      recent30dNgpSecs: [360, 340, 350, 330],
      now,
    });
    expect(fromNgp).toBeGreaterThan(3000);
    expect(fromNgp! % 60).toBe(0);

    // Priority 4: null when no inputs exist
    expect(
      computeEstimatedFinishSec({
        eventDistanceM: 10000,
        recentPbs: [],
        thresholdPaceSec: null,
        recent30dNgpSecs: [],
        now,
      }),
    ).toBeNull();
  });
});
