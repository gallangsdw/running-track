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

  it('handles empty candidates, null targets/zones, interval/race zones, and deterministic tie-breaks', () => {
    const emptyRes = resolveDayActivityMatches(
      {
        id: 's-empty',
        sessionType: 'easy',
        targetDistanceM: 8000,
        targetDurationSec: 2700,
      },
      [],
    );
    expect(emptyRes.linkedActivityId).toBeNull();
    expect(emptyRes.extraActivityIds).toEqual([]);

    const intervalScore = computeMatchScore(
      {
        id: 'act-int',
        distanceM: 9000,
        movingSec: 2700,
        zoneSeconds: { z1: 300, z2: 600, z3: 300, z4: 900, z5: 600 },
      },
      {
        id: 's-int',
        sessionType: 'interval',
        targetDistanceM: null,
        targetDurationSec: null,
      },
    );
    expect(intervalScore.distanceFit).toBe(0.5);
    expect(intervalScore.durationFit).toBe(0.5);
    expect(intervalScore.zoneFit).toBeCloseTo(1500 / 2700, 3);

    const raceRes = resolveDayActivityMatches(
      {
        id: 's-race',
        sessionType: 'race',
        targetDistanceM: 10_000,
        targetDurationSec: 3000,
      },
      [
        {
          id: 'b-act',
          distanceM: 10_000,
          movingSec: 3000,
          zoneSeconds: { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 },
        },
        {
          id: 'a-act',
          distanceM: 10_000,
          movingSec: 3000,
          zoneSeconds: null,
        },
      ],
    );
    // Both score 0.90; tie-break sorts by activityId ascending -> 'a-act'
    expect(raceRes.linkedActivityId).toBe('a-act');
    expect(raceRes.extraActivityIds).toEqual(['b-act']);

    // Strength activity hanya boleh match ke sesi strength, tidak ke sesi lari
    const runDayRes = resolveDayActivityMatches(
      {
        id: 's-easy',
        sessionType: 'easy',
        targetDistanceM: 6000,
        targetDurationSec: 2400,
      },
      [
        {
          id: 'act-strength',
          sportType: 'Strength',
          distanceM: 0,
          movingSec: 2400,
          zoneSeconds: { z1: 1200, z2: 1200, z3: 0, z4: 0, z5: 0 },
        },
      ],
    );
    expect(runDayRes.linkedActivityId).toBeNull();
    expect(runDayRes.extraActivityIds).toEqual(['act-strength']);

    const strengthDayRes = resolveDayActivityMatches(
      {
        id: 's-strength',
        sessionType: 'strength',
        targetDistanceM: null,
        targetDurationSec: 2400,
      },
      [
        {
          id: 'act-run',
          sportType: 'Run',
          distanceM: 5000,
          movingSec: 1800,
          zoneSeconds: null,
        },
        {
          id: 'act-strength-2',
          sportType: 'Strength',
          distanceM: 0,
          movingSec: 2300,
          zoneSeconds: { z1: 900, z2: 1200, z3: 200, z4: 0, z5: 0 },
        },
      ],
    );
    expect(strengthDayRes.linkedActivityId).toBe('act-strength-2');
    expect(strengthDayRes.extraActivityIds).toEqual(['act-run']);
  });
});
