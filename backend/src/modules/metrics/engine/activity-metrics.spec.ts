import { describe, expect, it } from 'vitest';
import { analyzeActivityMetrics } from './activity-metrics';

describe('analyzeActivityMetrics', () => {
  it('analyzes a full 45-min run with Huawei 5s HR and detects metrics + PB', () => {
    const durationSec = 2700; // 45 min at 3.8 m/s (~10.26 km)
    const time = Array.from({ length: durationSec }, (_, i) => i);
    const velocity = time.map(() => 3.8);
    // Huawei 5s HR samples
    const heartrate = time.map((t) => (t % 5 === 0 ? 162 : null));
    const altitude = time.map((t) => 15 + Math.sin(t / 300) * 5);
    const cadence = time.map(() => 176);

    const res = analyzeActivityMetrics(
      {
        externalId: 'run-1',
        source: 'intervals_icu',
        startedAt: new Date('2026-11-28T06:00:00Z'),
        elapsedSec: durationSec,
        movingSec: durationSec,
        distanceM: durationSec * 3.8,
        sportType: 'Run',
        hasHeartRate: true,
        laps: [],
        streams: { time, velocity, heartrate, altitude, cadence },
      },
      {
        zoneModel: 'threshold_pace',
        thresholdPaceSec: 263, // ~3.80 m/s
        lthr: 170,
        hrMax: 192,
        restingHr: 52,
      },
    );

    expect(res.movingSec).toBe(durationSec);
    expect(res.rtss).toBeGreaterThan(70);
    expect(res.hrtss).not.toBeNull();
    expect(res.isEstimated).toBe(false);
    expect(res.avgHr).toBe(162);
    expect(res.avgCadence).toBe(176);
    expect(res.streamPreview.sampleCount).toBe(450);
    expect(res.detectedPbs.map((p) => p.bucket)).toEqual(['1k', '5k', '10k']);
    expect(res.recoveryHours).toBeGreaterThan(20);
  });

  it('handles streamless activity without HR and marks isEstimated = true', () => {
    const res = analyzeActivityMetrics(
      {
        externalId: 'run-no-stream',
        source: 'file_import',
        startedAt: new Date('2026-11-29T06:00:00Z'),
        elapsedSec: 1800,
        movingSec: 1800,
        distanceM: 5000,
        sportType: 'Run',
        hasHeartRate: false,
        laps: [],
        streams: { time: [] },
      },
      {
        zoneModel: 'threshold_pace',
        thresholdPaceSec: 300,
      },
    );

    expect(res.isEstimated).toBe(true);
    expect(res.rtss).toBeGreaterThan(0);
    expect(res.hrtss).toBeNull();
    expect(res.hrDriftPct).toBeNull();
    expect(res.zoneSeconds.z2).toBe(1800);
  });

  it('uses Friel % LTHR HR zones with isEstimated = false when HR coverage >= 50%', () => {
    const durationSec = 600;
    const time = Array.from({ length: durationSec }, (_, i) => i);
    const velocity = time.map(() => 3.3); // pace Z2 (~303 s/km)
    // LTHR = 170: Z2 max 150, Z5 min 170
    const heartrate = time.map((t) => (t < 300 ? 145 : 174));

    const res = analyzeActivityMetrics(
      {
        externalId: 'run-hr-zones-ok',
        source: 'intervals_icu',
        startedAt: new Date('2026-12-01T06:00:00Z'),
        elapsedSec: durationSec,
        movingSec: durationSec,
        distanceM: durationSec * 3.3,
        sportType: 'Run',
        hasHeartRate: true,
        laps: [],
        streams: { time, velocity, heartrate },
      },
      {
        zoneModel: 'hr_zones',
        thresholdPaceSec: 250,
        lthr: 170,
        hrMax: 190,
      },
    );

    expect(res.isEstimated).toBe(false);
    expect(res.zoneSeconds.z2).toBe(300);
    expect(res.zoneSeconds.z5).toBe(300);
  });

  it('falls back to pace zones with isEstimated = true when HR coverage < 50% under hr_zones', () => {
    const durationSec = 600;
    const time = Array.from({ length: durationSec }, (_, i) => i);
    // 3.3 m/s (< 3.48 m/s = Z2 untuk thresholdPaceSec 250)
    const velocity = time.map(() => 3.3);
    // Hanya 30% awal yang memiliki sampel HR
    const heartrate = time.map((t) => (t < 180 ? 175 : null));

    const res = analyzeActivityMetrics(
      {
        externalId: 'run-hr-zones-low-cov',
        source: 'intervals_icu',
        startedAt: new Date('2026-12-02T06:00:00Z'),
        elapsedSec: durationSec,
        movingSec: durationSec,
        distanceM: durationSec * 3.3,
        sportType: 'Run',
        hasHeartRate: true,
        laps: [],
        streams: { time, velocity, heartrate },
      },
      {
        zoneModel: 'hr_zones',
        thresholdPaceSec: 250,
        lthr: 170,
        hrMax: 190,
      },
    );

    expect(res.isEstimated).toBe(true);
    expect(res.zoneSeconds.z2).toBe(durationSec);
    expect(res.zoneSeconds.z5).toBe(0);
  });

  it('computes HR-based load and clears pace/distance/PB fields for Strength activities', () => {
    const durationSec = 2400;
    const time = Array.from({ length: durationSec }, (_, i) => i);
    const heartrate = time.map(() => 135);

    const res = analyzeActivityMetrics(
      {
        externalId: 'strength-1',
        source: 'intervals_icu',
        startedAt: new Date('2026-12-03T07:00:00Z'),
        elapsedSec: durationSec,
        movingSec: durationSec,
        distanceM: 0,
        sportType: 'Strength',
        hasHeartRate: true,
        laps: [],
        streams: { time, heartrate },
      },
      {
        zoneModel: 'hr_zones',
        thresholdPaceSec: 300,
        lthr: 170,
        hrMax: 190,
      },
    );

    expect(res.distanceM).toBe(0);
    expect(res.avgPaceSec).toBeNull();
    expect(res.detectedPbs).toEqual([]);
    expect(res.rtss).toBe(0);
    expect(res.hrtss).toBeGreaterThan(0);
    expect(res.avgHr).toBe(135);
  });
});
