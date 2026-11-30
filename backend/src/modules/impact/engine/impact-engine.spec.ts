import { describe, expect, it } from 'vitest';
import { evaluateImpactAnalysis } from './impact-engine';

describe('impact-engine', () => {
  it('classifies all 4 impact levels accurately based on load, loadRatio, and Z4+Z5 duration', () => {
    const baseZones = { z1: 600, z2: 1200, z3: 0, z4: 0, z5: 0 };

    const ringan = evaluateImpactAnalysis({
      load: 35,
      atlBefore: 50,
      movingSec: 1800,
      distanceM: 5000,
      zoneSeconds: baseZones,
      hrDriftPct: 2.1,
      recoveryHours: 18,
      isEstimated: false,
      appMode: 'free',
      matchStatus: 'unlinked',
    });
    expect(ringan.level).toBe('ringan');
    expect(ringan.level_label).toBe('Dampak ringan');
    expect(ringan.verdict).toBe('extra');
    expect(ringan.drift_annotation).toEqual({ detected: false });

    const sedang = evaluateImpactAnalysis({
      load: 64,
      atlBefore: 55,
      movingSec: 2700,
      distanceM: 8000,
      zoneSeconds: { z1: 300, z2: 1200, z3: 600, z4: 600, z5: 0 },
      hrDriftPct: 3.1,
      recoveryHours: 24,
      isEstimated: false,
      appMode: 'free',
      matchStatus: 'unlinked',
    });
    expect(sedang.level).toBe('sedang');

    const berat = evaluateImpactAnalysis({
      load: 95,
      atlBefore: 60, // LoadRatio = 1.58 (> 1.25)
      movingSec: 3600,
      distanceM: 12000,
      zoneSeconds: { z1: 300, z2: 900, z3: 600, z4: 1500, z5: 300 },
      hrDriftPct: 4.5,
      recoveryHours: 46,
      isEstimated: false,
      appMode: 'free',
      matchStatus: 'unlinked',
    });
    expect(berat.level).toBe('berat');

    const sangatBerat = evaluateImpactAnalysis({
      load: 145,
      atlBefore: 65,
      movingSec: 7200,
      distanceM: 22000,
      zoneSeconds: { z1: 0, z2: 3600, z3: 1800, z4: 1500, z5: 300 },
      hrDriftPct: 8.5,
      driftStartKm: 14.2,
      recoveryHours: 68,
      isEstimated: false,
      appMode: 'free',
      matchStatus: 'unlinked',
    });
    expect(sangatBerat.level).toBe('sangat_berat');
    expect(sangatBerat.drift_annotation).toEqual({
      detected: true,
      km_mark: 14.2,
      note: 'drift mulai km 14.2',
    });
  });

  it('determines all 4 Training verdicts and populates Kenapa factors', () => {
    // 1. on_plan
    const onPlan = evaluateImpactAnalysis({
      load: 70,
      atlBefore: 60,
      movingSec: 3000,
      distanceM: 10000,
      zoneSeconds: { z1: 300, z2: 900, z3: 300, z4: 1350, z5: 150 },
      hrDriftPct: 3.1,
      recoveryHours: 36,
      isEstimated: false,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'threshold',
        title: 'Threshold 10K',
        targetDistanceM: 10000,
        targetDurationSec: 3000,
        targetLoad: 68,
      },
    });
    expect(onPlan.verdict).toBe('on_plan');
    expect(onPlan.verdict_label).toBe('Sesuai rencana');
    expect(onPlan.factors.length).toBeGreaterThanOrEqual(4);

    // 2. harder (Easy session with HR Drift > 7%)
    const harderEasy = evaluateImpactAnalysis({
      load: 50,
      atlBefore: 55,
      movingSec: 3000,
      distanceM: 8000,
      zoneSeconds: { z1: 600, z2: 2100, z3: 300, z4: 0, z5: 0 },
      hrDriftPct: 8.2,
      driftStartKm: 5.4,
      recoveryHours: 29,
      isEstimated: false,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'easy',
        title: 'Easy 8K',
        targetDistanceM: 8000,
        targetDurationSec: 3000,
        targetLoad: 48,
      },
    });
    expect(harderEasy.verdict).toBe('harder');
    expect(harderEasy.verdict_label).toBe('Lebih keras dari target');

    // 3. below_target (distance < 80% target)
    const below = evaluateImpactAnalysis({
      load: 30,
      atlBefore: 55,
      movingSec: 1500,
      distanceM: 4500,
      zoneSeconds: { z1: 300, z2: 1200, z3: 0, z4: 0, z5: 0 },
      hrDriftPct: null,
      recoveryHours: 16,
      isEstimated: true,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'easy',
        title: 'Easy 10K',
        targetDistanceM: 10000,
        targetDurationSec: 3600,
        targetLoad: 55,
      },
    });
    expect(below.verdict).toBe('below_target');
    expect(below.verdict_label).toBe('Di bawah target');
    expect(below.is_estimated).toBe(true);
    // No HR -> drift_annotation omitted and HR Drift factor omitted
    expect(below.drift_annotation).toBeUndefined();
    expect(below.factors.some((f) => f.metric === 'HR Drift')).toBe(false);
    expect(below.factors.some((f) => f.metric === 'Sumber Intensitas')).toBe(true);
  });

  it('covers interval, race, rest sessions, drift 5-7% fallback km_mark, and short non-estimated runs', () => {
    const interval = evaluateImpactAnalysis({
      load: 88,
      atlBefore: 50,
      movingSec: 2400,
      distanceM: 8000,
      zoneSeconds: { z1: 300, z2: 900, z3: 300, z4: 450, z5: 450 },
      hrDriftPct: 5.8, // >= 5 without explicit driftStartKm -> fallback km_mark
      recoveryHours: 40,
      isEstimated: false,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'interval',
        title: 'VO2max 5x1K',
        targetDistanceM: 8000,
        targetDurationSec: 2400,
        targetLoad: 85,
      },
    });
    expect(interval.verdict).toBe('on_plan');
    expect(interval.drift_annotation?.detected).toBe(true);
    expect(interval.drift_annotation?.km_mark).toBe(4.4);

    const race = evaluateImpactAnalysis({
      load: 95,
      atlBefore: 60,
      movingSec: 2500,
      distanceM: 10000,
      zoneSeconds: { z1: 0, z2: 100, z3: 600, z4: 1200, z5: 600 },
      hrDriftPct: null,
      recoveryHours: 48,
      isEstimated: false,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'race',
        title: '10K Race',
        targetDistanceM: 10000,
        targetDurationSec: 2500,
      },
    });
    expect(race.level).toBe('sangat_berat');
    expect(race.verdict).toBe('on_plan');
    expect(race.summary).toContain('Durasi singkat tanpa evaluasi HR drift');

    const restExtra = evaluateImpactAnalysis({
      load: 20,
      atlBefore: 40,
      movingSec: 900,
      distanceM: 2500,
      zoneSeconds: { z1: 900, z2: 0, z3: 0, z4: 0, z5: 0 },
      hrDriftPct: null,
      recoveryHours: 10,
      isEstimated: false,
      appMode: 'training',
      matchStatus: 'linked',
      plannedSession: {
        sessionType: 'rest',
      },
    });
    expect(restExtra.verdict).toBe('extra');
  });
});
