const MS_PER_DAY = 86_400_000;

export interface BlockProgressInput {
  blockStartDate: string; // YYYY-MM-DD
  eventDate: string; // YYYY-MM-DD
  todayWibDate: string; // YYYY-MM-DD
  totalNonRestSessions: number;
  completedNonRestSessions: number;
}

export interface BlockProgressResult {
  currentWeek: number;
  totalWeeks: number;
  progressPct: number;
}

export interface RecentPbCandidate {
  distanceBucket: string;
  elapsedSec: number;
  achievedAt: Date;
}

export interface ComputeEstimatedFinishInput {
  eventDistanceM: number;
  recentPbs: RecentPbCandidate[];
  thresholdPaceSec?: number | null;
  recent30dNgpSecs: number[];
  avgWeeklyDistance4wM?: number | null;
  now?: Date;
}

const PB_PROJECTION_DISTANCE_M: Record<string, number> = {
  '5k': 5000,
  '10k': 10000,
  hm: 21097.5,
};

export function computeBlockProgress(
  input: BlockProgressInput,
): BlockProgressResult {
  const startMs = Date.parse(`${input.blockStartDate}T00:00:00Z`);
  const eventMs = Date.parse(`${input.eventDate}T00:00:00Z`);
  const todayMs = Date.parse(`${input.todayWibDate}T00:00:00Z`);

  const totalDays = Math.max(1, Math.round((eventMs - startMs) / MS_PER_DAY));
  const totalWeeks = Math.max(
    1,
    Math.ceil((eventMs - startMs) / (7 * MS_PER_DAY)),
  );
  const elapsedDays = Math.floor((todayMs - startMs) / MS_PER_DAY);
  const currentWeek = Math.min(
    totalWeeks,
    Math.max(1, Math.floor(elapsedDays / 7) + 1),
  );

  const rawPct =
    input.totalNonRestSessions > 0
      ? (input.completedNonRestSessions / input.totalNonRestSessions) * 100
      : (Math.max(0, elapsedDays) / totalDays) * 100;

  return {
    currentWeek,
    totalWeeks,
    progressPct: Math.min(100, Math.max(0, Math.round(rawPct))),
  };
}

function median(values: number[]): number | null {
  if (values.length === 0) {
    return null;
  }
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1
    ? sorted[mid]
    : (sorted[mid - 1] + sorted[mid]) / 2;
}

function selectClosestPb(
  candidates: RecentPbCandidate[],
  eventDistanceM: number,
  nowMs: number,
  maxAgeDays: number,
): { d1M: number; t1Sec: number } | null {
  const maxAgeMs = maxAgeDays * MS_PER_DAY;
  let best: { d1M: number; t1Sec: number; diff: number } | null = null;

  for (const pb of candidates) {
    const d1M = PB_PROJECTION_DISTANCE_M[pb.distanceBucket];
    if (!d1M || pb.elapsedSec <= 0) {
      continue;
    }
    const ageMs = nowMs - pb.achievedAt.getTime();
    if (ageMs < 0 || ageMs > maxAgeMs) {
      continue;
    }
    const diff = Math.abs(d1M - eventDistanceM);
    if (
      !best ||
      diff < best.diff ||
      (diff === best.diff && d1M > best.d1M)
    ) {
      best = { d1M, t1Sec: pb.elapsedSec, diff };
    }
  }

  return best ? { d1M: best.d1M, t1Sec: best.t1Sec } : null;
}

export function computeEstimatedFinishSec(
  input: ComputeEstimatedFinishInput,
): number | null {
  if (!Number.isFinite(input.eventDistanceM) || input.eventDistanceM <= 0) {
    return null;
  }

  const nowMs = (input.now ?? new Date()).getTime();
  const k =
    input.eventDistanceM >= 42195 && (input.avgWeeklyDistance4wM ?? 0) < 45000
      ? 1.07
      : 1.06;

  let base: { d1M: number; t1Sec: number } | null =
    selectClosestPb(input.recentPbs, input.eventDistanceM, nowMs, 90) ??
    selectClosestPb(input.recentPbs, input.eventDistanceM, nowMs, 180);

  if (
    !base &&
    typeof input.thresholdPaceSec === 'number' &&
    Number.isFinite(input.thresholdPaceSec) &&
    input.thresholdPaceSec > 0
  ) {
    base = {
      d1M: 10000,
      t1Sec: 10 * 1.015 * input.thresholdPaceSec,
    };
  }

  if (!base) {
    const validNgp = input.recent30dNgpSecs.filter(
      (v) => typeof v === 'number' && Number.isFinite(v) && v > 0,
    );
    const medNgp = median(validNgp);
    if (medNgp !== null) {
      base = {
        d1M: 5000,
        t1Sec: 5 * 0.9 * medNgp,
      };
    }
  }

  if (!base) {
    return null;
  }

  const projected = base.t1Sec * Math.pow(input.eventDistanceM / base.d1M, k);
  const step = input.eventDistanceM >= 10000 ? 60 : 5;
  return Math.max(step, Math.round(projected / step) * step);
}
