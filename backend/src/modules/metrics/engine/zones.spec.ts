import { describe, expect, it } from 'vitest';
import { normalizeStream } from './stream-normalizer';
import {
  calculateVdotFromRace,
  computeZoneSeconds,
  resolveZoneBoundaries,
  riegelPredictTimeSec,
  velocityAtVdotIntensityMps,
} from './zones';

describe('zones', () => {
  it('resolves default % Threshold Pace model accurately', () => {
    const b = resolveZoneBoundaries({
      zoneModel: 'threshold_pace',
      thresholdPaceSec: 250, // v_T = 4.0 m/s
    });

    expect(b.model).toBe('threshold_pace');
    expect(b.thresholdVelocityMps).toBeCloseTo(4.0, 5);
    expect(b.paceZones[0].maxVelocityMps).toBeCloseTo(3.12, 2); // 78% of 4.0
    expect(b.paceZones[1].maxVelocityMps).toBeCloseTo(3.48, 2); // 87% of 4.0
    expect(b.paceZones[2].maxVelocityMps).toBeCloseTo(3.8, 2); // 95% of 4.0
    expect(b.paceZones[3].maxVelocityMps).toBeCloseTo(4.12, 2); // 103% of 4.0
    expect(b.paceZones[4].maxVelocityMps).toBeNull();
  });

  it('computes Daniels/VDOT and inverse velocities accurately', () => {
    // 5K in 20:00 (1200s) -> VDOT ~ 49.8
    const vdot = calculateVdotFromRace(5000, 1200);
    expect(vdot).toBeGreaterThan(48);
    expect(vdot).toBeLessThan(52);

    const thresholdVel = velocityAtVdotIntensityMps(vdot, 0.88);
    expect(thresholdVel).toBeGreaterThan(3.7);
    expect(thresholdVel).toBeLessThan(4.1);

    const b = resolveZoneBoundaries({
      zoneModel: 'daniels_vdot',
      targetRaceDistanceM: 5000,
      targetRaceTimeSec: 1200,
    });
    expect(b.model).toBe('daniels_vdot');
    expect(b.vdot).toBeCloseTo(vdot, 2);
    expect(b.paceZones[0].label).toContain('Easy');
  });

  it('predicts Event-based Riegel zones from target race', () => {
    // 10K in 45:00 -> HM predicted ~ 1:39:30 (Riegel exponent 1.06)
    const hmPred = riegelPredictTimeSec(10000, 2700, 21097.5);
    expect(hmPred).toBeGreaterThan(5900);
    expect(hmPred).toBeLessThan(6100);

    const b = resolveZoneBoundaries({
      zoneModel: 'event_based',
      targetRaceDistanceM: 10000,
      targetRaceTimeSec: 2700,
    });
    expect(b.model).toBe('event_based');
    // 60m threshold should be slightly slower than 45m 10K pace (270 s/km)
    expect(b.thresholdPaceSec).toBeGreaterThan(270);
    expect(b.thresholdPaceSec).toBeLessThan(285);
  });

  it('resolves HR zones (Friel %LTHR and Karvonen %HRR)', () => {
    const friel = resolveZoneBoundaries({
      zoneModel: 'hr_zones',
      lthr: 170,
      hrMax: 192,
      restingHr: 52,
    });
    expect(friel.hrMethod).toBe('friel_lthr');
    expect(friel.hrZones[3].maxHr).toBe(169);
    expect(friel.hrZones[4].minHr).toBe(170);

    const karvonen = resolveZoneBoundaries({
      zoneModel: 'hr_zones',
      hrZoneMethod: 'karvonen_hrr',
      hrMax: 190,
      restingHr: 50,
    });
    expect(karvonen.hrMethod).toBe('karvonen_hrr');
    // HRR = 140 -> 60% = 134, 70% = 148, 80% = 162, 90% = 176
    expect(karvonen.hrZones[1].minHr).toBe(134);
    expect(karvonen.hrZones[4].minHr).toBe(176);
  });

  it('classifies stream seconds into zones and falls back to pace when HR is missing', () => {
    const time = Array.from({ length: 100 }, (_, i) => i);
    // 50s at 3.3 m/s (Z2 for v_T=4.0), 50s at 4.0 m/s (Z4 for v_T=4.0)
    const velocity = time.map((t) => (t < 50 ? 3.3 : 4.0));

    const noHrStream = normalizeStream({ time, velocity });
    const fallbackResult = computeZoneSeconds(noHrStream, {
      zoneModel: 'hr_zones',
      thresholdPaceSec: 250,
      lthr: 170,
    });

    expect(fallbackResult.usedPaceFallback).toBe(true);
    expect(fallbackResult.zoneSeconds.z2).toBeGreaterThanOrEqual(45);
    expect(fallbackResult.zoneSeconds.z4).toBeGreaterThanOrEqual(45);

    const withHrStream = normalizeStream({
      time,
      velocity,
      heartrate: time.map((t) => (t < 50 ? 150 : 175)),
    });
    const hrResult = computeZoneSeconds(withHrStream, {
      zoneModel: 'hr_zones',
      thresholdPaceSec: 250,
      lthr: 170,
    });

    expect(hrResult.usedPaceFallback).toBe(false);
    expect(hrResult.zoneSeconds.z2).toBe(50);
    expect(hrResult.zoneSeconds.z5).toBe(50);

    // Coverage HR < 50% (40% valid HR samples) harus memicu pace fallback
    const partialHrStream = normalizeStream({
      time,
      velocity,
      heartrate: time.map((t) => (t < 40 ? 150 : null)),
    });
    const partialFallbackResult = computeZoneSeconds(partialHrStream, {
      zoneModel: 'hr_zones',
      thresholdPaceSec: 250,
      lthr: 170,
    });

    expect(partialFallbackResult.usedPaceFallback).toBe(true);
    expect(partialFallbackResult.zoneSeconds.z2).toBeGreaterThanOrEqual(45);
    expect(partialFallbackResult.zoneSeconds.z4).toBeGreaterThanOrEqual(45);
  });

  it('supports daniels_vdot fallback from thresholdPaceSec and event_based fallback without target race', () => {
    const vdotDirect = resolveZoneBoundaries({
      zoneModel: 'daniels_vdot',
      vdot: 52,
    });
    expect(vdotDirect.vdot).toBe(52);

    const vdotFromThreshold = resolveZoneBoundaries({
      zoneModel: 'daniels_vdot',
      thresholdPaceSec: 260,
    });
    expect(vdotFromThreshold.vdot).toBeGreaterThan(45);

    const eventFallback = resolveZoneBoundaries({
      zoneModel: 'event_based',
      thresholdPaceSec: 280,
    });
    expect(eventFallback.thresholdPaceSec).toBe(280);
  });
});
