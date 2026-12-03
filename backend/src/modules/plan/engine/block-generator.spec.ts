import { describe, expect, it } from 'vitest';
import {
  generateTrainingBlock,
  isQualitySessionType,
} from './block-generator';
import { TrainingMethodology } from './types';

describe('Plan Engine — block-generator', () => {
  const baseInput = {
    eventName: 'Jakarta Half Marathon',
    eventDistanceM: 21_097,
    startDate: '2026-01-05',
    eventDate: '2026-03-29', // 12 minggu
    targetTimeSec: 6000, // 1:40:00
    methodology: 'threshold' as TrainingMethodology,
    trainingDaysPerWeek: 4,
    longRunDayOfWeek: 0, // Minggu
    initialWeeklyVolumeKm: 40,
    currentCtl: 42,
    thresholdPaceSec: 280,
    lthr: 172,
    hrMax: 192,
  };

  it('generates all 4 phases + 7-day recovery and obeys +10% cap, deload every 4th week, and no back-to-back quality', () => {
    const result = generateTrainingBlock(baseInput);

    expect(result.requiresRiskConfirmation).toBe(false);
    expect(result.phases.map((p) => p.phase)).toEqual([
      'base',
      'build',
      'peak',
      'taper',
      'recovery',
    ]);
    expect(result.recoveryEndDate).toBe('2026-04-05');

    // Race session on eventDate
    const raceSession = result.sessions.find(
      (s) => s.scheduledDate === baseInput.eventDate,
    );
    expect(raceSession?.sessionType).toBe('race');
    expect(raceSession?.targetDistanceM).toBe(21_097);

    // 7 recovery days after eventDate
    const recoverySessions = result.sessions.filter(
      (s) => s.phase === 'recovery',
    );
    expect(recoverySessions).toHaveLength(7);
    expect(recoverySessions.every((s) => s.sessionType === 'easy' || s.sessionType === 'rest')).toBe(true);

    // Deload week at week 4 and week 8 (-22%)
    const week4 = result.weeklySummary[3];
    const week3 = result.weeklySummary[2];
    expect(week4.isDeload).toBe(true);
    expect(week4.plannedDistanceKm).toBeCloseTo(week3.plannedDistanceKm * 0.78, 0);

    // Weekly growth <= 10% between consecutive non-deload weeks
    let prevBuildKm = result.weeklySummary[0].plannedDistanceKm;
    for (let i = 1; i < result.weeklySummary.length; i++) {
      const w = result.weeklySummary[i];
      if (!w.isDeload && w.phase !== 'taper') {
        expect(w.plannedDistanceKm).toBeLessThanOrEqual(prevBuildKm * 1.1 + 0.15);
        prevBuildKm = w.plannedDistanceKm;
      }
    }

    // No back-to-back quality sessions across the entire block
    for (let i = 1; i < result.sessions.length; i++) {
      const prev = result.sessions[i - 1];
      const curr = result.sessions[i];
      if (isQualitySessionType(prev.sessionType)) {
        expect(isQualitySessionType(curr.sessionType)).toBe(false);
      }
    }
  });

  it('triggers Norwegian safety guard when weekly volume < 50 km or CTL < 40', () => {
    const lowVol = generateTrainingBlock({
      ...baseInput,
      methodology: 'norwegian',
      initialWeeklyVolumeKm: 42,
      currentCtl: 45,
    });
    expect(lowVol.requiresRiskConfirmation).toBe(true);
    expect(lowVol.riskWarnings.length).toBeGreaterThan(0);

    const lowCtl = generateTrainingBlock({
      ...baseInput,
      methodology: 'norwegian',
      initialWeeklyVolumeKm: 60,
      currentCtl: 35,
    });
    expect(lowCtl.requiresRiskConfirmation).toBe(true);

    const safe = generateTrainingBlock({
      ...baseInput,
      methodology: 'norwegian',
      trainingDaysPerWeek: 5,
      initialWeeklyVolumeKm: 65,
      currentCtl: 50,
    });
    expect(safe.requiresRiskConfirmation).toBe(false);
    expect(safe.riskWarnings).toEqual([]);
  });

  it('supports all 6 methodologies including daniels VDOT pace targets and short blocks', () => {
    const methodologies: TrainingMethodology[] = [
      'threshold',
      'polarized',
      'pyramidal',
      'norwegian',
      'daniels',
      'base',
    ];

    for (const m of methodologies) {
      const block = generateTrainingBlock({
        ...baseInput,
        methodology: m,
        initialWeeklyVolumeKm: 55,
        currentCtl: 45,
      });
      expect(block.methodology).toBe(m);
      expect(block.vdotUsed).toBeGreaterThan(20);
      expect(block.sessions.length).toBeGreaterThan(10);
    }

    // Short 2-week block
    const shortBlock = generateTrainingBlock({
      ...baseInput,
      startDate: '2026-03-16',
      eventDate: '2026-03-29',
      vdot: 48,
    });
    expect(shortBlock.phases.map((p) => p.phase)).toEqual([
      'build',
      'taper',
      'recovery',
    ]);

    // 1-week block & fallback without thresholdPaceSec/targetTimeSec/vdot
    const oneWeek = generateTrainingBlock({
      ...baseInput,
      startDate: '2026-03-23',
      eventDate: '2026-03-29',
      targetTimeSec: null,
      thresholdPaceSec: null,
      vdot: null,
    });
    expect(oneWeek.phases.map((p) => p.phase)).toEqual(['taper', 'recovery']);

    // 3-week block where eventDate lands on idx 0 of final week -> H-1 must NOT be quality
    const crossWeekRace = generateTrainingBlock({
      ...baseInput,
      startDate: '2026-01-05',
      eventDate: '2026-01-19', // 15 days -> week 3 starts 2026-01-19 (idx 0)
    });
    expect(crossWeekRace.phases.map((p) => p.phase)).toEqual([
      'base',
      'build',
      'taper',
      'recovery',
    ]);
    const hMinus1 = crossWeekRace.sessions.find(
      (s) => s.scheduledDate === '2026-01-18',
    );
    expect(hMinus1).toBeDefined();
    expect(isQualitySessionType(hMinus1!.sessionType)).toBe(false);
  });
});
