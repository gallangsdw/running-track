import { describe, expect, it } from 'vitest';
import {
  buildLttbStreamPreview,
  lttbSelectIndices,
  normalizeStream,
  toColumnarStream,
} from './stream-normalizer';

describe('stream-normalizer', () => {
  it('handles empty streams gracefully using fallback summary', () => {
    const res = normalizeStream(
      { time: [] },
      { elapsedSec: 1800, movingSec: 1750, distanceM: 5000 },
    );

    expect(res.timeSec).toEqual([]);
    expect(res.elapsedSec).toBe(1800);
    expect(res.movingSec).toBe(1750);
    expect(res.totalDistanceM).toBe(5000);
    expect(res.hasHeartRate).toBe(false);
    expect(res.validHrCoverageRatio).toBe(0);

    const preview = buildLttbStreamPreview(res, 450);
    expect(preview.sampleCount).toBe(0);
  });

  it('builds 1s grid, interpolates Huawei 5s HR linearly, and leaves >30s HR gaps null', () => {
    // 0..60s stream: HR recorded every 5s up to t=10, then gap until t=50 (40s gap > 30s), then t=55
    const time: number[] = [];
    const velocity: Array<number | null> = [];
    const heartrate: Array<number | null> = [];

    for (let t = 0; t <= 60; t += 1) {
      time.push(100 + t);
      velocity.push(3.0);
      if (t === 0) heartrate.push(140);
      else if (t === 5) heartrate.push(145);
      else if (t === 10) heartrate.push(150);
      else if (t === 50) heartrate.push(160);
      else if (t === 55) heartrate.push(165);
      else heartrate.push(null);
    }

    const res = normalizeStream({ time, velocity, heartrate });

    expect(res.timeSec[0]).toBe(0);
    expect(res.timeSec.length).toBe(61);
    expect(res.elapsedSec).toBe(61);
    expect(res.movingSec).toBe(61);
    expect(res.hasHeartRate).toBe(true);

    // Linear HR interpolation between t=0 (140) and t=5 (145)
    expect(res.hr[0]).toBe(140);
    expect(res.hr[1]).toBe(141);
    expect(res.hr[2]).toBe(142);
    expect(res.hr[5]).toBe(145);
    expect(res.hr[10]).toBe(150);

    // Gap from t=10 to t=50 is 40s (> 30s) -> must stay null
    expect(res.hr[20]).toBeNull();
    expect(res.hr[35]).toBeNull();
    expect(res.hr[49]).toBeNull();

    // Gap from t=50 to t=55 is 5s (<= 30s) -> interpolated
    expect(res.hr[50]).toBe(160);
    expect(res.hr[52]).toBe(162);
    expect(res.hr[55]).toBe(165);
    expect(res.hr[60]).toBeNull();
  });

  it('detects auto-pause (< 0.5 m/s) and excludes paused seconds from movingSec and distance', () => {
    const time = Array.from({ length: 20 }, (_, i) => i);
    const velocity = time.map((t) => (t >= 8 && t <= 12 ? 0.2 : 3.5));

    const res = normalizeStream({ time, velocity });

    // t=8..12 (5 seconds) paused
    expect(res.movingMask.slice(0, 8).every(Boolean)).toBe(true);
    expect(res.movingMask.slice(8, 13).every((v) => !v)).toBe(true);
    expect(res.movingMask.slice(13).every(Boolean)).toBe(true);
    expect(res.movingSec).toBe(15);
    expect(res.paceSec[10]).toBeNull();
    // Moving seconds contributing to cumulativeDistanceM: t=1..7 (7) + t=13..19 (7) = 14s * 3.5 = 49m
    expect(res.totalDistanceM).toBeCloseTo(49, 5);
  });

  it('suppresses single-second GPS velocity spikes via 5s rolling median + EMA(0.25)', () => {
    const time = Array.from({ length: 30 }, (_, i) => i);
    const velocity = time.map((t) => (t === 15 ? 9.5 : 3.0)); // huge 1s GPS spike at t=15

    const res = normalizeStream({ time, velocity });

    // At t=15, median over [13..17] = [3,3,9.5,3,3] is 3.0 -> EMA stays ~3.0 (pace ~333.3 s/km)
    expect(res.velocitySmoothMps[15]).toBeCloseTo(3.0, 2);
    expect(res.paceSec[15]).toBeCloseTo(333.3, 1);
  });

  it('derives velocity from GPS latlng when velocity stream is absent', () => {
    // Moving north ~3.33 m/s (approx 0.00003 deg lat per second)
    const time = Array.from({ length: 15 }, (_, i) => i);
    const latlng: Array<[number, number]> = time.map((t) => [
      -6.2 + t * 0.00003,
      106.8,
    ]);

    const res = normalizeStream({ time, latlng });
    expect(res.movingSec).toBeGreaterThanOrEqual(12);
    expect(res.velocityRawMps[5]!).toBeGreaterThan(2.5);
    expect(res.velocityRawMps[5]!).toBeLessThan(4.0);
  });

  it('preserves peaks/valleys with LTTB and downsamples multi-series preview to 450 points', () => {
    const x = Array.from({ length: 2000 }, (_, i) => i);
    const y = x.map((t) => {
      if (t === 500) return 220; // sharp peak
      if (t === 1500) return 450; // sharp valley/peak
      return 300 + Math.sin(t / 40) * 15;
    });

    const indices = lttbSelectIndices(x, y, 100);
    expect(indices.length).toBe(100);
    expect(indices[0]).toBe(0);
    expect(indices[indices.length - 1]).toBe(1999);
    expect(indices).toContain(500);
    expect(indices).toContain(1500);

    const normalized = normalizeStream({
      time: x,
      velocity: x.map((t) => (t === 500 ? 4.8 : 3.2)),
      heartrate: x.map((t) => 140 + (t % 30)),
      altitude: x.map((t) => 10 + Math.sin(t / 100) * 12),
      latlng: x.map((t) => [-6.2 + t * 0.00001, 106.8]),
    });

    const columnar = toColumnarStream(normalized);
    expect(columnar.v).toBe(1);
    expect(columnar.sampleRateHz).toBe(1);

    const preview = buildLttbStreamPreview(columnar, 450);
    expect(preview.sampleCount).toBe(450);
    expect(preview.timeSec.length).toBe(450);
    expect(preview.paceSec.length).toBe(450);
    expect(preview.hr.length).toBe(450);
    expect(preview.altM.length).toBe(450);
    expect(preview.timeSec[0]).toBe(0);
    expect(preview.timeSec[449]).toBe(1999);
  });

  it('handles lttb edge cases (threshold <= 2, null-only channels)', () => {
    expect(lttbSelectIndices([], [], 10)).toEqual([]);
    expect(lttbSelectIndices([0, 1, 2], [1, 2, 3], 1)).toEqual([0]);
    expect(lttbSelectIndices([0, 1, 2, 3], [1, 2, 3, 4], 2)).toEqual([0, 3]);

    const res = normalizeStream({ time: [0, 1, 2, 3, 4] });
    const previewSmall = buildLttbStreamPreview(res, 2);
    expect(previewSmall.sampleCount).toBe(2);
    const previewAllNull = buildLttbStreamPreview(res, 3);
    expect(previewAllNull.sampleCount).toBe(3);
  });
});
