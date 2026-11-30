import { describe, expect, it } from 'vitest';
import { computeGapAndNgp } from './gap-ngp';
import { computeHrDriftAndEf } from './hr-drift-ef';
import { normalizeStream } from './stream-normalizer';

describe('hr-drift-ef', () => {
  it('returns null hrDriftPct when duration < 25 minutes or HR coverage < 90%', () => {
    const shortTime = Array.from({ length: 1200 }, (_, i) => i); // 20 mins
    const shortStream = normalizeStream({
      time: shortTime,
      velocity: shortTime.map(() => 3.2),
      heartrate: shortTime.map(() => 145),
    });
    const gap = computeGapAndNgp(shortStream);
    const res = computeHrDriftAndEf(
      shortStream,
      gap.gapVelocityMps,
      gap.ngpMps,
      145,
      { z1: 0, z2: 1200, z3: 0, z4: 0, z5: 0 },
    );

    expect(res.hrDriftPct).toBeNull();
    expect(res.efficiencyFactor).not.toBeNull();
    expect(res.isAerobicEfEligible).toBe(false); // < 30 mins
  });

  it('ignores first 10 min warm-up and detects HR drift + driftStartKm on cardiac drift', () => {
    // 50 minutes (3000s) steady 3.33 m/s (200 m/min)
    // First 10m (0..600): HR 135
    // P1 (600..1800): HR 140 -> EF1 = 200/140 = 1.4286
    // P2 (1800..3000): HR 156 -> EF2 = 200/156 = 1.2821 -> Drift = ~10.26%
    const totalSec = 3000;
    const time = Array.from({ length: totalSec }, (_, i) => i);
    const velocity = time.map(() => 3.333);
    const heartrate = time.map((t) => {
      if (t < 600) return 135;
      if (t < 1800) return 140;
      return 156;
    });

    const stream = normalizeStream({ time, velocity, heartrate });
    const gap = computeGapAndNgp(stream);
    const res = computeHrDriftAndEf(
      stream,
      gap.gapVelocityMps,
      gap.ngpMps,
      148,
      { z1: 0, z2: 2400, z3: 600, z4: 0, z5: 0 },
    );

    expect(res.hrDriftPct).not.toBeNull();
    expect(res.hrDriftPct!).toBeGreaterThan(9.5);
    expect(res.hrDriftPct!).toBeLessThan(11);
    expect(res.driftStartKm).not.toBeNull();
    expect(res.driftStartKm!).toBeCloseTo(6.0, 0);
    expect(res.isAerobicEfEligible).toBe(true);
  });

  it('computes low HR drift and no driftStartKm on steady aerobic run', () => {
    const totalSec = 2400; // 40 min
    const time = Array.from({ length: totalSec }, (_, i) => i);
    const stream = normalizeStream({
      time,
      velocity: time.map(() => 3.2),
      heartrate: time.map((t) => (t < 1500 ? 142 : 144)),
    });
    const gap = computeGapAndNgp(stream);
    const res = computeHrDriftAndEf(
      stream,
      gap.gapVelocityMps,
      gap.ngpMps,
      143,
      { z1: 0, z2: 2400, z3: 0, z4: 0, z5: 0 },
    );

    expect(res.hrDriftPct).not.toBeNull();
    expect(res.hrDriftPct!).toBeLessThan(3);
    expect(res.driftStartKm).toBeNull();
    expect(res.isAerobicEfEligible).toBe(true);
  });
});
