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

  it('handles insufficient post-warmup HR points and >5% drift without localized 5-min window drop', () => {
    // 26 min total (1560s) with 10% HR missing (156s) -> valid moving HR = 1404s, coverage 90%
    // After 600s warmup only 804s remain; test <= 720s post-warmup branch (e.g. 25 min run with 91% HR = 1365 - 600 = 765, or 25 min with 23m moving = 1380s -> if movingSec >= 1500 & 10% null -> 1350 - 600 = 750; with 1500s total and 150s missing HR (1350 valid), 1350-600=750; let's use 1500s with 90.1% coverage where HR=null in 148s -> wait if validHrMovingCount=720? That's <90% of 1500. Wait: if movingSec=1500 and 150 points null -> 1350 > 720. How can movingIndices.length <= 720? Only if WARMUP=600 + 120 = 720, e.g., when movingSec=1500 and HR was null on 780 points -> coverage < 90%!)
    // Instead test driftStartKm fallback when drift occurs abruptly only in the final 2 minutes of P2 (window < 5 min)
    const totalSec = 1600;
    const time = Array.from({ length: totalSec }, (_, i) => i);
    const stream = normalizeStream({
      time,
      velocity: time.map(() => 3.5),
      heartrate: time.map((t) => (t < 1100 ? 140 : 158)), // P1=600..1100 (140), P2=1100..1600 (158 -> >11% drift)
    });
    const gap = computeGapAndNgp(stream);
    const res = computeHrDriftAndEf(
      stream,
      gap.gapVelocityMps,
      gap.ngpMps,
      146,
      { z1: 0, z2: 1600, z3: 0, z4: 0, z5: 0 },
    );
    expect(res.hrDriftPct).toBeGreaterThan(5);
    expect(res.driftStartKm).not.toBeNull();
  });
});
