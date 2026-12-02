import { describe, expect, it } from 'vitest';
import { computeMatchScore, resolveDayActivityMatches } from './auto-match';

describe('Plan Engine — auto-match', () => {
  it('computes MatchScore = 0.50*DistanceFit + 0.30*DurationFit + 0.20*ZoneFit', () => {
    const result = computeMatchScore(
      {
        id: 'act-1',
        distanceM: 10_000,
        movingSec: 3000,
        zoneSeconds: { z1: 200, z2: 2200, z3: 400, z4: 200, z5: 0 }, // 2400/3000 = 0.8 in z1+z2
      },
      {
        id: 'sess-1',
        sessionType: 'easy',
        targetDistanceM: 10_000,
        targetDurationSec: 3000,
      },
    );

    expect(result.distanceFit).toBe(1);
    expect(result.durationFit).toBe(1);
    expect(result.zoneFit).toBe(0.8);
    expect(result.score).toBe(0.96);
  });

  it('links only the highest-scoring activity on a 2-run day and marks others extra', () => {
    const resolution = resolveDayActivityMatches(
      {
        id: 'sess-threshold',
        sessionType: 'threshold',
        targetDistanceM: 12_000,
        targetDurationSec: 3400,
      },
      [
        {
          id: 'morning-shakeout',
          distanceM: 4000,
          movingSec: 1400,
          zoneSeconds: { z1: 900, z2: 500, z3: 0, z4: 0, z5: 0 },
        },
        {
          id: 'evening-threshold',
          distanceM: 11_800,
          movingSec: 3350,
          zoneSeconds: { z1: 300, z2: 800, z3: 400, z4: 1850, z5: 0 },
        },
      ],
    );

    expect(resolution.linkedActivityId).toBe('evening-threshold');
    expect(resolution.extraActivityIds).toEqual(['morning-shakeout']);
  });

  it('marks all activities as extra on rest days or when no session exists', () => {
    const restRes = resolveDayActivityMatches(
      {
        id: 'sess-rest',
        sessionType: 'rest',
        targetDistanceM: null,
        targetDurationSec: null,
      },
      [{ id: 'act-1', distanceM: 5000, movingSec: 1800, zoneSeconds: null }],
    );

    expect(restRes.linkedActivityId).toBeNull();
    expect(restRes.extraActivityIds).toEqual(['act-1']);
  });
});
