import { describe, expect, it } from 'vitest';
import {
  computeGapAndNgp,
  gapAdjustmentFactor,
  minettiEnergyCost,
} from './gap-ngp';
import { normalizeStream } from './stream-normalizer';

describe('gap-ngp', () => {
  it('computes Minetti energy cost and clamps extreme grades [-0.45, 0.45]', () => {
    expect(minettiEnergyCost(0)).toBeCloseTo(3.6, 5);
    expect(gapAdjustmentFactor(0)).toBeCloseTo(1.0, 5);

    // Uphill (+10%) costs significantly more energy than flat
    expect(gapAdjustmentFactor(0.1)).toBeGreaterThan(1.4);

    // Gentle downhill (-10%) is easier than flat
    expect(gapAdjustmentFactor(-0.1)).toBeLessThan(1.0);

    // Clamping at bounds
    expect(minettiEnergyCost(0.8)).toBeCloseTo(minettiEnergyCost(0.45), 5);
    expect(minettiEnergyCost(-0.8)).toBeCloseTo(minettiEnergyCost(-0.45), 5);
  });

  it('computes faster GAP on uphill and higher NGP on variable pacing vs steady', () => {
    const time = Array.from({ length: 120 }, (_, i) => i);

    // Steady flat 4.0 m/s
    const steadyFlat = normalizeStream({
      time,
      velocity: time.map(() => 4.0),
      altitude: time.map(() => 20),
    });
    const flatGap = computeGapAndNgp(steadyFlat);
    expect(flatGap.avgGapPaceSec).toBeCloseTo(250, 0);
    expect(flatGap.ngpSec).toBeCloseTo(250, 0);
    expect(flatGap.elevGainM).toBe(0);

    // Steady uphill (+8% grade at 4.0 m/s -> 0.32 m rise per second)
    const steadyUphill = normalizeStream({
      time,
      velocity: time.map(() => 4.0),
      altitude: time.map((t) => 20 + t * 0.32),
    });
    const uphillGap = computeGapAndNgp(steadyUphill);
    expect(uphillGap.avgGapPaceSec!).toBeLessThan(200);
    expect(uphillGap.elevGainM).toBeGreaterThan(30);

    // Variable surges (alternating 30s @ 3.0 m/s and 30s @ 5.0 m/s, average = 4.0 m/s)
    // 4th-power mean must produce faster NGP (higher m/s, lower sec/km) than steady 4.0 m/s
    const surges = normalizeStream({
      time,
      velocity: time.map((t) => (Math.floor(t / 30) % 2 === 0 ? 3.0 : 5.0)),
      altitude: time.map(() => 20),
    });
    const surgesGap = computeGapAndNgp(surges);
    expect(surgesGap.ngpMps!).toBeGreaterThan(4.05);
    expect(surgesGap.ngpSec!).toBeLessThan(247);
  });

  it('returns null NGP/GAP on empty or fully paused stream and handles <30s moving stream', () => {
    const empty = normalizeStream({ time: [] });
    const res = computeGapAndNgp(empty);
    expect(res.avgGapPaceSec).toBeNull();
    expect(res.ngpMps).toBeNull();
    expect(res.elevGainM).toBe(0);

    const pausedOnly = normalizeStream({
      time: [0, 1, 2, 3, 4],
      velocity: [0, 0.1, 0, 0.2, 0],
    });
    expect(computeGapAndNgp(pausedOnly).ngpMps).toBeNull();

    const shortRun = normalizeStream({
      time: Array.from({ length: 15 }, (_, i) => i),
      velocity: Array.from({ length: 15 }, () => 4.0),
      altitude: Array.from({ length: 15 }, (_, i) => 50 - i * 0.2), // downhill -> elevLossM
    });
    const shortGap = computeGapAndNgp(shortRun);
    expect(shortGap.ngpMps).toBeGreaterThan(3.0);
    expect(shortGap.ngpMps).toBeLessThan(3.8);
    expect(shortGap.elevLossM).toBeGreaterThanOrEqual(1);
  });
});
