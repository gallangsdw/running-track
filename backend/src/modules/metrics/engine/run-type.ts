import { ZoneSecondsMap } from '../../../database/schema';

export type RunTypeLabel =
  | 'Easy'
  | 'Recovery'
  | 'Tempo'
  | 'Threshold'
  | 'Interval'
  | 'Long Run'
  | 'Race'
  | 'Strength';

export interface ResolveRunTypeAndTitleInput {
  sportType?: string | null;
  matchStatus?: string | null;
  plannedSessionType?: string | null;
  plannedSessionTitle?: string | null;
  storedTitle?: string | null;
  distanceM: number;
  movingSec: number;
  rtss?: number | null;
  zoneSeconds?: ZoneSecondsMap | null;
  lapAvgPacesSec?: Array<number | null | undefined>;
  avgRunDistance30dM?: number | null;
}

export interface ResolvedRunTypeAndTitle {
  runTypeLabel: RunTypeLabel;
  title: string;
}

const LINKED_SESSION_LABEL_MAP: Record<string, RunTypeLabel> = {
  race: 'Race',
  interval: 'Interval',
  threshold: 'Threshold',
  long: 'Long Run',
  easy: 'Easy',
  strength: 'Strength',
};

const GENERIC_TITLES = new Set([
  'morning run',
  'afternoon run',
  'evening run',
  'night run',
  'outdoor run',
  'running',
  'lari',
]);

export function isGenericActivityTitle(title: string | null | undefined): boolean {
  if (!title) {
    return true;
  }
  const normalized = title.trim().toLowerCase();
  return normalized.length === 0 || GENERIC_TITLES.has(normalized);
}

function computeCoefficientOfVariation(values: number[]): number {
  if (values.length < 2) {
    return 0;
  }
  const mean = values.reduce((sum, v) => sum + v, 0) / values.length;
  if (mean <= 0) {
    return 0;
  }
  const variance =
    values.reduce((sum, v) => sum + (v - mean) * (v - mean), 0) / values.length;
  return Math.sqrt(variance) / mean;
}

export function resolveRunTypeLabel(
  input: ResolveRunTypeAndTitleInput,
): RunTypeLabel {
  if (input.sportType === 'Strength') {
    return 'Strength';
  }
  if (
    input.matchStatus === 'linked' &&
    input.plannedSessionType &&
    input.plannedSessionType in LINKED_SESSION_LABEL_MAP
  ) {
    return LINKED_SESSION_LABEL_MAP[input.plannedSessionType];
  }

  const zs = input.zoneSeconds;
  const z1 = zs?.z1 ?? 0;
  const z2 = zs?.z2 ?? 0;
  const z3 = zs?.z3 ?? 0;
  const z4 = zs?.z4 ?? 0;
  const z5 = zs?.z5 ?? 0;
  const totalZoneSec = z1 + z2 + z3 + z4 + z5;

  if (totalZoneSec > 0) {
    const validLapPaces = (input.lapAvgPacesSec ?? []).filter(
      (p): p is number => typeof p === 'number' && Number.isFinite(p) && p > 0,
    );
    const cv =
      validLapPaces.length >= 4
        ? computeCoefficientOfVariation(validLapPaces)
        : 0;

    if (
      z5 / totalZoneSec >= 0.12 ||
      (z5 >= 180 && validLapPaces.length >= 4 && cv >= 0.12)
    ) {
      return 'Interval';
    }

    if ((z4 + z5) / totalZoneSec >= 0.25 || z4 >= 720) {
      return 'Threshold';
    }

    if (
      (z3 + z4) / totalZoneSec >= 0.45 &&
      z3 / totalZoneSec >= 0.3 &&
      z3 + z4 >= 900
    ) {
      return 'Tempo';
    }
  }

  const longRunThresholdM = Math.max(
    14000,
    1.35 * Math.max(0, input.avgRunDistance30dM ?? 0),
  );
  if (input.distanceM >= longRunThresholdM || input.movingSec >= 5400) {
    return 'Long Run';
  }

  if (
    (input.distanceM <= 6000 || input.movingSec <= 2100) &&
    totalZoneSec > 0 &&
    (z1 + z2) / totalZoneSec >= 0.85 &&
    (input.rtss ?? 0) < 35
  ) {
    return 'Recovery';
  }

  return 'Easy';
}

export function formatFallbackActivityTitle(
  runTypeLabel: RunTypeLabel,
  distanceM: number,
): string {
  const safeDistanceM = Math.max(0, Number.isFinite(distanceM) ? distanceM : 0);

  if (safeDistanceM >= 45000) {
    return `Ultra ${(safeDistanceM / 1000).toFixed(1)} km`;
  }
  if (safeDistanceM >= 41800 && safeDistanceM <= 43200) {
    return 'Marathon';
  }
  if (safeDistanceM >= 20800 && safeDistanceM <= 21700) {
    return 'Half-Marathon';
  }
  if (safeDistanceM >= 14700 && safeDistanceM <= 15500) {
    return '15K';
  }
  if (safeDistanceM >= 9750 && safeDistanceM <= 10400) {
    return '10K';
  }
  if (safeDistanceM >= 4850 && safeDistanceM <= 5300) {
    return '5K';
  }

  const distanceKm = (safeDistanceM / 1000).toFixed(1);
  return runTypeLabel === 'Long Run'
    ? 'Long run'
    : `${runTypeLabel} ${distanceKm} km`;
}

export function resolveRunTypeAndTitle(
  input: ResolveRunTypeAndTitleInput,
): ResolvedRunTypeAndTitle {
  const runTypeLabel = resolveRunTypeLabel(input);
  const storedTrimmed = input.storedTitle?.trim() ?? '';
  const hasCustomStoredTitle =
    storedTrimmed.length > 0 && !isGenericActivityTitle(storedTrimmed);

  if (
    input.matchStatus === 'linked' &&
    input.plannedSessionTitle &&
    input.plannedSessionTitle.trim().length > 0 &&
    !hasCustomStoredTitle
  ) {
    return {
      runTypeLabel,
      title: input.plannedSessionTitle.trim(),
    };
  }

  if (hasCustomStoredTitle) {
    return {
      runTypeLabel,
      title: storedTrimmed,
    };
  }

  if (runTypeLabel === 'Strength') {
    return {
      runTypeLabel,
      title: hasCustomStoredTitle ? storedTrimmed : 'Strength Training',
    };
  }

  return {
    runTypeLabel,
    title: formatFallbackActivityTitle(runTypeLabel, input.distanceM),
  };
}
