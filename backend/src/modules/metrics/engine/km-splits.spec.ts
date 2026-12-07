import { describe, expect, it } from 'vitest';
import { buildKmSplitsFromStream } from './km-splits';
import { NormalizedStream } from './types';

function makeNormalizedStream(params: {
  totalSeconds: number;
  speedMps: number;
  withHr?: boolean;
  withCadence?: boolean;
  withAlt?: boolean;
}): NormalizedStream {
  const {
    totalSeconds,
    speedMps,
    withHr = true,
    withCadence = true,
    withAlt = true,
  } = params;

  const n = totalSeconds + 1;
  const timeSec = Array.from({ length: n }, (_, i) => i);
  const cumulativeDistanceM = timeSec.map((t) => t * speedMps);
  const movingMask = timeSec.map(() => true);
  const hr = timeSec.map((t) => (withHr ? 145 + Math.floor(t / 300) : null));
  const cadence = timeSec.map((t) => (withCadence ? 172 + (t % 5) : null));
  const altM = timeSec.map((t) => (withAlt ? 10 + t * 0.01 : null));

  return {
    timeSec,
    lat: timeSec.map(() => null),
    lng: timeSec.map(() => null),
    altM,
    velocityRawMps: timeSec.map(() => speedMps),
    velocitySmoothMps: timeSec.map(() => speedMps),
    paceSec: timeSec.map(() => (speedMps > 0 ? 1000 / speedMps : null)),
    hr,
    cadence,
    movingMask,
    cumulativeDistanceM,
    elapsedSec: totalSeconds,
    movingSec: totalSeconds,
    totalDistanceM: totalSeconds * speedMps,
    hasHeartRate: withHr,
    validHrCoverageRatio: withHr ? 1 : 0,
  };
}

describe('buildKmSplitsFromStream', () => {
  it('splits a 5.3 km run into 6 laps (5 x 1000m + 300m residual) with metrics', () => {
    // 5300m at 3.3333 m/s (~300s/km = 5:00/km) -> 1590s total
    const normalized = makeNormalizedStream({
      totalSeconds: 1590,
      speedMps: 5300 / 1590,
      withHr: true,
      withCadence: true,
      withAlt: true,
    });

    const laps = buildKmSplitsFromStream(normalized, { targetDistanceM: 5300 });

    expect(laps).toHaveLength(6);
    expect(laps.map((l) => l.lapIndex)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(laps.slice(0, 5).map((l) => l.distanceM)).toEqual([
      1000, 1000, 1000, 1000, 1000,
    ]);
    expect(laps[5].distanceM).toBe(300);

    for (const lap of laps.slice(0, 5)) {
      expect(lap.durationSec).toBe(300);
      expect(lap.avgPaceSec).toBe(300);
      expect(lap.avgHr).toBeGreaterThanOrEqual(145);
      expect(lap.avgCadence).toBeGreaterThanOrEqual(172);
      expect(lap.elevGainM).toBeGreaterThan(0);
    }

    expect(laps[5].durationSec).toBe(90);
    expect(laps[5].avgPaceSec).toBe(300);
  });

  it('produces a single lap for a short run under 1 km', () => {
    const normalized = makeNormalizedStream({
      totalSeconds: 225,
      speedMps: 750 / 225,
    });

    const laps = buildKmSplitsFromStream(normalized, { targetDistanceM: 750 });

    expect(laps).toHaveLength(1);
    expect(laps[0]).toMatchObject({
      lapIndex: 1,
      distanceM: 750,
      durationSec: 225,
      avgPaceSec: 300,
    });
  });

  it('handles streams without HR, cadence, or altitude cleanly', () => {
    const normalized = makeNormalizedStream({
      totalSeconds: 630,
      speedMps: 2100 / 630,
      withHr: false,
      withCadence: false,
      withAlt: false,
    });

    const laps = buildKmSplitsFromStream(normalized, { targetDistanceM: 2100 });

    expect(laps).toHaveLength(3);
    expect(laps.map((l) => l.distanceM)).toEqual([1000, 1000, 100]);
    for (const lap of laps) {
      expect(lap.avgHr).toBeNull();
      expect(lap.avgCadence).toBeNull();
      expect(lap.elevGainM).toBeNull();
      expect(lap.durationSec).toBeGreaterThan(0);
      expect(lap.avgPaceSec).toBe(300);
    }
  });

  it('returns empty array safely when stream is empty', () => {
    const normalized = makeNormalizedStream({
      totalSeconds: 0,
      speedMps: 3.3,
    });
    normalized.timeSec = [];
    normalized.cumulativeDistanceM = [];

    expect(buildKmSplitsFromStream(normalized)).toEqual([]);
  });
});
