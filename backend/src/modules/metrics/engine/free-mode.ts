import { ReadinessStatus, ZoneBoundaries } from './types';

export type WeeklyTargetSource = 'user' | 'auto';
export type DailySuggestionType =
  | 'rest'
  | 'recovery'
  | 'easy'
  | 'threshold'
  | 'long';

export interface DailySuggestionPayload {
  type: DailySuggestionType;
  title: string;
  targetZone: string | null;
  distanceRangeKm: [number, number] | null;
  paceMinSec: number | null;
  paceMaxSec: number | null;
  reason: string;
}

export interface ResolveWeeklyTargetInput {
  userWeeklyTargetDistanceM?: number | null;
  completedIsoWeekDistancesM: number[];
}

export interface ComputeDailySuggestionInput {
  recoveryHours: number;
  readinessScore: number | null;
  readinessStatus: ReadinessStatus | null;
  tsb: number;
  hasHardRunInLast36h: boolean;
  hasHighIntensityInLast48h: boolean;
  isWeekendWib: boolean;
  hasLongRunThisIsoWeek: boolean;
  weeklyDistanceM: number;
  weeklyTargetDistanceM: number;
  remainingDaysInIsoWeek: number;
  boundaries: ZoneBoundaries;
}

export function formatPaceClock(secPerKm: number): string {
  const safe = Math.max(60, Math.round(secPerKm));
  const min = Math.floor(safe / 60);
  const sec = safe % 60;
  return `${min}:${String(sec).padStart(2, '0')}`;
}

export function resolveWeeklyTargetDistanceM(input: ResolveWeeklyTargetInput): {
  weeklyTargetDistanceM: number;
  weeklyTargetSource: WeeklyTargetSource;
} {
  if (
    typeof input.userWeeklyTargetDistanceM === 'number' &&
    Number.isFinite(input.userWeeklyTargetDistanceM) &&
    input.userWeeklyTargetDistanceM > 0
  ) {
    return {
      weeklyTargetDistanceM: Math.round(input.userWeeklyTargetDistanceM),
      weeklyTargetSource: 'user',
    };
  }

  const validWeeks = input.completedIsoWeekDistancesM
    .filter((d) => typeof d === 'number' && Number.isFinite(d) && d >= 0)
    .slice(0, 4);

  if (validWeeks.length < 2) {
    return {
      weeklyTargetDistanceM: 20000,
      weeklyTargetSource: 'auto',
    };
  }

  const avg = validWeeks.reduce((sum, d) => sum + d, 0) / validWeeks.length;
  const rounded = Math.round(avg / 5000) * 5000;
  return {
    weeklyTargetDistanceM: Math.max(15000, rounded),
    weeklyTargetSource: 'auto',
  };
}

function getZonePaceRange(
  boundaries: ZoneBoundaries,
  zoneKey: 'z1' | 'z2' | 'z4',
): { fastSec: number; slowSec: number } {
  const z1 = boundaries.paceZones.find((z) => z.zone === 'z1');
  const z2 = boundaries.paceZones.find((z) => z.zone === 'z2');
  const z4 = boundaries.paceZones.find((z) => z.zone === 'z4');

  if (zoneKey === 'z1') {
    const fast = Math.round(
      z2?.minPaceSecPerKm ?? boundaries.thresholdPaceSec * 1.18,
    );
    const slow = Math.round(
      (z1?.minPaceSecPerKm ?? z2?.maxPaceSecPerKm ?? boundaries.thresholdPaceSec * 1.29) +
        25,
    );
    return { fastSec: Math.min(fast, slow), slowSec: Math.max(fast, slow) };
  }

  if (zoneKey === 'z4') {
    const fast = Math.round(
      z4?.minPaceSecPerKm ?? boundaries.thresholdPaceSec * 0.95,
    );
    const slow = Math.round(
      z4?.maxPaceSecPerKm ?? boundaries.thresholdPaceSec * 1.05,
    );
    return { fastSec: Math.min(fast, slow), slowSec: Math.max(fast, slow) };
  }

  const fast = Math.round(
    z2?.minPaceSecPerKm ?? boundaries.thresholdPaceSec * 1.13,
  );
  const slow = Math.round(
    z2?.maxPaceSecPerKm ?? boundaries.thresholdPaceSec * 1.29,
  );
  return { fastSec: Math.min(fast, slow), slowSec: Math.max(fast, slow) };
}

export function computeDailySuggestion(
  input: ComputeDailySuggestionInput,
): DailySuggestionPayload {
  const recHours = Math.max(0, input.recoveryHours);
  const readinessPoor =
    input.readinessStatus === 'perlu_pulih' ||
    (input.readinessScore !== null && input.readinessScore < 50);

  // 1. Rest
  if (recHours >= 24 || readinessPoor || input.tsb < -20) {
    const triggers: string[] = [];
    if (recHours >= 24) {
      triggers.push(`sisa pemulihan ${Math.round(recHours)} jam`);
    }
    if (readinessPoor) {
      triggers.push(
        input.readinessScore !== null
          ? `readiness ${input.readinessScore}`
          : 'status readiness perlu pulih',
      );
    }
    if (input.tsb < -20) {
      triggers.push(`TSB ${Math.round(input.tsb)}`);
    }
    return {
      type: 'rest',
      title: 'Istirahat atau jalan santai 20–30 mnt',
      targetZone: null,
      distanceRangeKm: null,
      paceMinSec: null,
      paceMaxSec: null,
      reason: `Prioritaskan pemulihan (${triggers.join(', ')}).`,
    };
  }

  // 2. Recovery
  if ((recHours >= 12 && recHours < 24) || input.hasHardRunInLast36h) {
    const { fastSec, slowSec } = getZonePaceRange(input.boundaries, 'z1');
    const trigger =
      recHours >= 12
        ? `sisa pemulihan ${Math.round(recHours)} jam`
        : 'sesi berat dalam 24–36 jam terakhir';
    return {
      type: 'recovery',
      title: `Recovery 4–5 km · Z1–Z2 · ${formatPaceClock(fastSec)}–${formatPaceClock(slowSec)}`,
      targetZone: 'Z1–Z2',
      distanceRangeKm: [4, 5],
      paceMinSec: fastSec,
      paceMaxSec: slowSec,
      reason: `Jaga intensitas tetap sangat ringan (${trigger}).`,
    };
  }

  const remainingM = Math.max(
    0,
    input.weeklyTargetDistanceM - input.weeklyDistanceM,
  );
  const readinessOptimal =
    input.readinessStatus === 'optimal' ||
    (input.readinessScore !== null && input.readinessScore >= 75);

  // 3. Threshold
  if (
    readinessOptimal &&
    recHours < 8 &&
    !input.hasHighIntensityInLast48h &&
    remainingM >= 6000
  ) {
    const { fastSec, slowSec } = getZonePaceRange(input.boundaries, 'z4');
    return {
      type: 'threshold',
      title: `Tempo / Threshold 7–9 km · Z4 · ${formatPaceClock(fastSec)}–${formatPaceClock(slowSec)}`,
      targetZone: 'Z4',
      distanceRangeKm: [7, 9],
      paceMinSec: fastSec,
      paceMaxSec: slowSec,
      reason: `Tubuh segar (readiness optimal, pemulihan ${Math.round(recHours)} jam) dan belum ada sesi keras dalam 48 jam.`,
    };
  }

  // 4. Long run (weekend WIB)
  if (
    input.isWeekendWib &&
    recHours < 12 &&
    !readinessPoor &&
    !input.hasLongRunThisIsoWeek
  ) {
    const minKm = Math.max(
      10,
      Math.round((input.weeklyTargetDistanceM * 0.25) / 1000),
    );
    const maxKm = Math.max(
      minKm + 2,
      Math.round((input.weeklyTargetDistanceM * 0.35) / 1000),
    );
    const { fastSec, slowSec } = getZonePaceRange(input.boundaries, 'z2');
    return {
      type: 'long',
      title: `Long run ${minKm}–${maxKm} km · Z2 · ${formatPaceClock(fastSec)}–${formatPaceClock(slowSec)}`,
      targetZone: 'Z2',
      distanceRangeKm: [minKm, maxKm],
      paceMinSec: fastSec,
      paceMaxSec: slowSec,
      reason: 'Akhir pekan siap untuk lari panjang aerobik karena belum ada Long Run minggu ini.',
    };
  }

  // 5. Easy (default)
  const daysLeft = Math.max(1, input.remainingDaysInIsoWeek);
  const dailyNeedKm = remainingM / 1000 / daysLeft;
  const floorBound =
    input.weeklyTargetDistanceM >= 20000 && remainingM >= 6000 ? 6 : 5;
  const clamped = Math.max(floorBound, Math.min(8, Math.round(dailyNeedKm)));
  const minKm =
    clamped >= 8 ? 7 : Math.max(floorBound, Math.min(6, clamped));
  const maxKm = Math.min(8, Math.max(minKm + 1, minKm + 2));
  const { fastSec, slowSec } = getZonePaceRange(input.boundaries, 'z2');

  return {
    type: 'easy',
    title: `Easy ${minKm}–${maxKm} km · Z2 · ${formatPaceClock(fastSec)}–${formatPaceClock(slowSec)}`,
    targetZone: 'Z2',
    distanceRangeKm: [minKm, maxKm],
    paceMinSec: fastSec,
    paceMaxSec: slowSec,
    reason: `Bangun volume aerobik harian (${(remainingM / 1000).toFixed(1)} km tersisa menuju target minggu ini).`,
  };
}
