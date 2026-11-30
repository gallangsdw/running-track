import { ReadinessResult, ReadinessStatus } from './types';

function clamp(v: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, v));
}

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

export function medianNumber(values: number[]): number | null {
  if (values.length === 0) {
    return null;
  }
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 0) {
    return (sorted[mid - 1] + sorted[mid]) / 2;
  }
  return sorted[mid];
}

/**
 * Recovery Time (Jam):
 * BaseHours = min(72, 6 + 0.35*Load + 0.25*t_Z4+Z5(mnt) + max(0, (HRDrift - 5)*1.5))
 * Modulasi SleepScore hari berikutnya: >=80 (-10%), <60 (+15%), lalu peluruhan linear 1 jam/jam.
 */
export function computeRecoveryHours(params: {
  load: number;
  z4PlusZ5Min: number;
  hrDriftPct?: number | null;
  nextDaySleepScore?: number | null;
  hoursElapsed?: number;
}): number {
  const driftPenalty = Math.max(0, ((params.hrDriftPct ?? 0) - 5) * 1.5);
  const baseHours = Math.min(
    72,
    Math.max(
      0,
      6 +
        0.35 * Math.max(0, params.load) +
        0.25 * Math.max(0, params.z4PlusZ5Min) +
        driftPenalty,
    ),
  );

  let modulated = baseHours;
  if (
    params.nextDaySleepScore !== undefined &&
    params.nextDaySleepScore !== null
  ) {
    if (params.nextDaySleepScore >= 80) {
      modulated = baseHours * 0.9;
    } else if (params.nextDaySleepScore < 60) {
      modulated = Math.min(72, baseHours * 1.15);
    }
  }

  const elapsed = Math.max(0, params.hoursElapsed ?? 0);
  return round1(Math.max(0, modulated - elapsed));
}

export function getReadinessStatusInfo(score: number): {
  status: ReadinessStatus;
  statusLabel: string;
} {
  if (score >= 75) {
    return { status: 'optimal', statusLabel: 'Optimal' };
  }
  if (score >= 50) {
    return { status: 'cukup', statusLabel: 'Cukup' };
  }
  return { status: 'perlu_pulih', statusLabel: 'Perlu pulih' };
}

/**
 * Readiness Score (0-100):
 * - S_TSB = clamp(50 + TSB * 1.6, 0, 100) (40%)
 * - S_Sleep = SleepScore (30%)
 * - S_RHR = clamp(85 - (RHR_today - median_RHR_14d) * 6, 0, 100) (30%)
 * Redistribusi bobot proporsional + penalti RecoveryTime > 24 jam bila wellness kosong.
 */
export function computeReadiness(params: {
  tsb: number;
  sleepScore?: number | null;
  rhrToday?: number | null;
  rhr14DayHistory?: number[];
  currentRecoveryHours?: number;
}): ReadinessResult {
  const tsbComponent = round1(clamp(50 + params.tsb * 1.6, 0, 100));
  const sleepComponent =
    params.sleepScore !== undefined && params.sleepScore !== null
      ? round1(clamp(params.sleepScore, 0, 100))
      : null;

  let rhrComponent: number | null = null;
  if (params.rhrToday !== undefined && params.rhrToday !== null) {
    const history = (params.rhr14DayHistory ?? []).filter(
      (v) => Number.isFinite(v) && v > 0,
    );
    const baseline = medianNumber(history) ?? params.rhrToday;
    const deltaRhr = params.rhrToday - baseline;
    rhrComponent = round1(clamp(85 - deltaRhr * 6, 0, 100));
  }

  const activeComponents: Array<{ value: number; weight: number }> = [
    { value: tsbComponent, weight: 0.4 },
  ];
  if (sleepComponent !== null) {
    activeComponents.push({ value: sleepComponent, weight: 0.3 });
  }
  if (rhrComponent !== null) {
    activeComponents.push({ value: rhrComponent, weight: 0.3 });
  }

  const totalWeight = activeComponents.reduce((s, c) => s + c.weight, 0);
  let weightedScore = activeComponents.reduce(
    (s, c) => s + c.value * (c.weight / totalWeight),
    0,
  );

  const usedFallbackWeights =
    sleepComponent === null || rhrComponent === null;
  if (usedFallbackWeights && (params.currentRecoveryHours ?? 0) > 24) {
    const recoveryPenalty = Math.min(
      25,
      ((params.currentRecoveryHours ?? 0) - 24) * 0.75,
    );
    weightedScore -= recoveryPenalty;
  }

  const score = Math.round(clamp(weightedScore, 0, 100));
  const { status, statusLabel } = getReadinessStatusInfo(score);

  return {
    score,
    status,
    statusLabel,
    tsbComponent,
    sleepComponent,
    rhrComponent,
    usedFallbackWeights,
  };
}
