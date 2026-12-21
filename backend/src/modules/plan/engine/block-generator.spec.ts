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

  it('prioritizes targetTimeSec for threshold & race paces and adds fitness gap warning without blocking', () => {
    const block = generateTrainingBlock({
      eventName: 'Target 10K',
      eventDistanceM: 10_000,
      startDate: '2026-12-08',
      eventDate: '2027-01-31',
      targetTimeSec: 4200, // 1:10:00 -> 7:00/km
      methodology: 'threshold',
      trainingDaysPerWeek: 4,
      longRunDayOfWeek: 0,
      initialWeeklyVolumeKm: 18,
      currentCtl: 20,
      thresholdPaceSec: 540, // 9:00/km profil jauh lebih lambat dari target (>3 VDOT gap)
      lthr: 168,
      hrMax: 190,
      vdot: null,
    });

    expect(block.requiresRiskConfirmation).toBe(false);
    expect(block.riskWarnings.length).toBeGreaterThan(0);

    const thresholdSession = block.sessions.find(
      (s) => s.sessionType === 'threshold',
    );
    expect(thresholdSession).toBeDefined();
    // Target 10K 7:00/km -> Threshold pace harus lebih cepat dari 7:30/km profil (sekitar 6:45-6:55/km)
    expect(thresholdSession!.targetPaceMinSec!).toBeLessThan(430);
    expect(thresholdSession!.targetPaceMaxSec!).toBeLessThan(435);

    const raceSession = block.sessions.find((s) => s.sessionType === 'race');
    expect(raceSession).toBeDefined();
    expect(raceSession!.targetDurationSec).toBe(4200);
    expect(raceSession!.targetPaceMinSec).toBe(415);
    expect(raceSession!.targetPaceMaxSec).toBe(425);
  });

  it('keeps race week mileage below peak week and matches weeklySummary to actual session distances', () => {
    for (const initialVol of [10, 18]) {
      const block = generateTrainingBlock({
        eventName: '10K Low Vol',
        eventDistanceM: 10_000,
        startDate: '2026-12-08',
        eventDate: '2027-01-31',
        targetTimeSec: 4200,
        methodology: 'threshold',
        trainingDaysPerWeek: 4,
        longRunDayOfWeek: 0,
        initialWeeklyVolumeKm: initialVol,
        currentCtl: 20,
      });

      const peakWeek = block.weeklySummary.find((w) => w.phase === 'peak');
      const raceWeek = block.weeklySummary[block.weeklySummary.length - 1];
      expect(peakWeek).toBeDefined();
      expect(raceWeek.plannedDistanceKm).toBeLessThanOrEqual(
        Math.max(peakWeek!.plannedDistanceKm, 14),
      );
      expect(raceWeek.sessionCount).toBeLessThanOrEqual(3); // maks 2 non-race + 1 race

      // Verifikasi plannedDistanceKm selalu cocok dengan sum(targetDistanceM) sesi di minggu tersebut
      for (let i = 0; i < block.weeklySummary.length; i++) {
        const w = block.weeklySummary[i];
        const nextStart = block.weeklySummary[i + 1]?.startDate ?? '2027-02-01';
        const weekSessions = block.sessions.filter(
          (s) =>
            s.phase !== 'recovery' &&
            s.scheduledDate >= w.startDate &&
            s.scheduledDate < nextStart,
        );
        const sumKm =
          Math.round(
            (weekSessions.reduce((acc, s) => acc + (s.targetDistanceM ?? 0), 0) /
              1000) *
              10,
          ) / 10;
        expect(w.plannedDistanceKm).toBe(sumKm);
      }
    }
  });

  it('aligns weeks to Monday-Sunday calendar boundaries for Tuesday startDate and Sunday eventDate', () => {
    const block = generateTrainingBlock({
      eventName: 'Target 10K',
      eventDistanceM: 10_000,
      startDate: '2026-12-08', // Selasa
      eventDate: '2027-01-31', // Minggu
      targetTimeSec: 4200,
      methodology: 'threshold',
      trainingDaysPerWeek: 4,
      longRunDayOfWeek: 0,
      initialWeeklyVolumeKm: 18,
      currentCtl: 20,
    });

    expect(block.weeklySummary).toHaveLength(8);
    expect(block.weeklySummary[0].startDate).toBe('2026-12-08');
    expect(block.weeklySummary[1].startDate).toBe('2026-12-14'); // Senin
    expect(block.weeklySummary[7].startDate).toBe('2027-01-25'); // Senin Race Week (25-31 Jan)

    const raceWeekSessions = block.sessions.filter(
      (s) =>
        s.phase !== 'recovery' &&
        s.scheduledDate >= '2027-01-25' &&
        s.scheduledDate <= '2027-01-31',
    );
    expect(raceWeekSessions).toHaveLength(7);
  });

  it('schedules strength sessions on non-running days in Base/Build/Peak while keeping at least 1 rest day', () => {
    const block = generateTrainingBlock({
      eventName: 'Target 10K',
      eventDistanceM: 10_000,
      startDate: '2026-12-08',
      eventDate: '2027-01-31',
      targetTimeSec: 4200,
      methodology: 'threshold',
      trainingDaysPerWeek: 4,
      longRunDayOfWeek: 0,
      initialWeeklyVolumeKm: 18,
      currentCtl: 20,
      includeStrength: true,
    });

    const strengthSessions = block.sessions.filter(
      (s) => s.sessionType === 'strength',
    );
    expect(strengthSessions.length).toBeGreaterThan(0);
    expect(
      strengthSessions.every(
        (s) =>
          s.targetDistanceM === null &&
          (s.targetDurationSec ?? 0) > 0 &&
          s.phase !== 'taper' &&
          s.phase !== 'recovery',
      ),
    ).toBe(true);

    // Pastikan setiap minggu non-taper memiliki minimal 1 hari rest penuh
    for (let i = 0; i < block.weeklySummary.length; i++) {
      const w = block.weeklySummary[i];
      if (w.phase === 'taper') continue;
      const nextStart = block.weeklySummary[i + 1]?.startDate ?? '2027-02-01';
      const weekRest = block.sessions.filter(
        (s) =>
          s.phase !== 'recovery' &&
          s.scheduledDate >= w.startDate &&
          s.scheduledDate < nextStart &&
          s.sessionType === 'rest',
      );
      expect(weekRest.length).toBeGreaterThanOrEqual(1);
    }
  });

  it('rotates Strength A/B/C/D dumbbell-only workout templates with complete segment metadata', () => {
    const block = generateTrainingBlock({
      eventName: 'Target 10K',
      eventDistanceM: 10_000,
      startDate: '2026-12-08',
      eventDate: '2027-01-31',
      targetTimeSec: 4200,
      methodology: 'threshold',
      trainingDaysPerWeek: 4,
      longRunDayOfWeek: 0,
      initialWeeklyVolumeKm: 18,
      currentCtl: 20,
      lthr: 170,
      includeStrength: true,
    });

    const strengthSessions = block.sessions.filter(
      (s) => s.sessionType === 'strength',
    );
    const titles = strengthSessions.map((s) => s.title);

    // Build / Base minggu non-deload: Strength A & B
    expect(titles.some((t) => t.startsWith('Strength A'))).toBe(true);
    expect(titles.some((t) => t.startsWith('Strength B'))).toBe(true);
    // Peak: Strength C
    const peakStrength = strengthSessions.filter((s) => s.phase === 'peak');
    expect(peakStrength.length).toBeGreaterThan(0);
    expect(peakStrength.every((s) => s.title.startsWith('Strength C'))).toBe(
      true,
    );
    // Deload (week 4: 2026-12-28..2027-01-03): Strength D
    const deloadWeek = block.weeklySummary.find((w) => w.isDeload);
    expect(deloadWeek).toBeDefined();
    const deloadIdx = block.weeklySummary.indexOf(deloadWeek!);
    const deloadEnd =
      block.weeklySummary[deloadIdx + 1]?.startDate ?? '2027-02-01';
    const deloadStrength = strengthSessions.filter(
      (s) =>
        s.scheduledDate >= deloadWeek!.startDate &&
        s.scheduledDate < deloadEnd,
    );
    expect(deloadStrength).toHaveLength(1);
    expect(deloadStrength[0].title).toContain('Strength D');
    expect(deloadStrength[0].targetDurationSec).toBe(1800);

    // Verifikasi durasi, HR 60-80% LTHR, dan kelengkapan segmen pada seluruh sesi strength
    const validCategories = new Set([
      'warmup',
      'lower',
      'upper_push',
      'upper_pull',
      'core',
      'cooldown',
    ]);
    for (const s of strengthSessions) {
      expect(s.targetDistanceM).toBeNull();
      expect(s.targetHrMin).toBe(Math.round(170 * 0.6));
      expect(s.targetHrMax).toBe(Math.round(170 * 0.8));
      if (s.title.startsWith('Strength A') || s.title.startsWith('Strength B')) {
        expect(s.targetDurationSec).toBe(2400);
      } else if (s.title.startsWith('Strength C')) {
        expect(s.targetDurationSec).toBe(2100);
      }

      expect(s.segments.length).toBeGreaterThanOrEqual(6);
      for (const seg of s.segments) {
        expect(validCategories.has(seg.category!)).toBe(true);
        expect(['dumbbell', 'bodyweight']).toContain(seg.equipment);
        expect(seg.description?.trim().length).toBeGreaterThan(10);
        if (seg.category !== 'warmup' && seg.category !== 'cooldown') {
          expect(seg.sets).toBeGreaterThan(0);
          expect(seg.reps?.trim().length).toBeGreaterThan(0);
          expect(seg.restSec).toBeGreaterThan(0);
        }
      }
    }
  });
});
