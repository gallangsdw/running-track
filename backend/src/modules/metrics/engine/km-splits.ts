import { RawLap } from '../../integrations/providers/data-provider.interface';
import { NormalizedStream } from './types';

const DEFAULT_SPLIT_DISTANCE_M = 1000;
const DEFAULT_MIN_RESIDUAL_DISTANCE_M = 20;
const ELEVATION_HYSTERESIS_M = 1.0;

export interface KmSplitOptions {
  targetDistanceM?: number;
  splitDistanceM?: number;
  minResidualDistanceM?: number;
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function computeSegmentElevGain(
  altM: Array<number | null>,
  fromIdx: number,
  toIdx: number,
): number | null {
  let hasAltitude = false;
  let lastRefAlt: number | null = null;
  let gain = 0;

  for (let t = fromIdx; t <= toIdx; t += 1) {
    const alt = altM[t];
    if (alt === null || alt === undefined || !Number.isFinite(alt)) {
      continue;
    }
    hasAltitude = true;
    if (lastRefAlt === null) {
      lastRefAlt = alt;
      continue;
    }
    const delta = alt - lastRefAlt;
    if (delta >= ELEVATION_HYSTERESIS_M) {
      gain += delta;
      lastRefAlt = alt;
    } else if (delta <= -ELEVATION_HYSTERESIS_M) {
      lastRefAlt = alt;
    }
  }

  return hasAltitude ? round1(gain) : null;
}

function computeSegmentLap(params: {
  lapIndex: number;
  normalized: NormalizedStream;
  distanceM: number;
  startTime: number;
  endTime: number;
  startIdx: number;
  endIdx: number;
}): RawLap {
  const {
    lapIndex,
    normalized,
    distanceM,
    startTime,
    endTime,
    startIdx,
    endIdx,
  } = params;

  let movingTime = 0;
  for (let t = startIdx + 1; t <= endIdx; t += 1) {
    const segLeft = Math.max(normalized.timeSec[t - 1], startTime);
    const segRight = Math.min(normalized.timeSec[t], endTime);
    const dt = Math.max(0, segRight - segLeft);
    if (normalized.movingMask[t]) {
      movingTime += dt;
    }
  }

  const rawElapsed = Math.max(0, endTime - startTime);
  const durationSec = Math.max(
    1,
    Math.round(movingTime > 0 ? movingTime : rawElapsed),
  );
  const roundedDistanceM = round1(distanceM);
  const avgPaceSec =
    roundedDistanceM > 0
      ? round1((durationSec / roundedDistanceM) * 1000)
      : null;

  const sampleFrom =
    startIdx === 0 && startTime === normalized.timeSec[0] ? 0 : startIdx + 1;

  let movingHrSum = 0;
  let movingHrCount = 0;
  let allHrSum = 0;
  let allHrCount = 0;

  let movingCadSum = 0;
  let movingCadCount = 0;
  let allCadSum = 0;
  let allCadCount = 0;

  for (let t = sampleFrom; t <= endIdx; t += 1) {
    const isMoving = normalized.movingMask[t];
    const hr = normalized.hr[t];
    if (hr !== null && hr !== undefined && Number.isFinite(hr) && hr > 0) {
      allHrSum += hr;
      allHrCount += 1;
      if (isMoving) {
        movingHrSum += hr;
        movingHrCount += 1;
      }
    }

    const cad = normalized.cadence[t];
    if (cad !== null && cad !== undefined && Number.isFinite(cad) && cad > 0) {
      allCadSum += cad;
      allCadCount += 1;
      if (isMoving) {
        movingCadSum += cad;
        movingCadCount += 1;
      }
    }
  }

  const avgHr =
    movingHrCount > 0
      ? Math.round(movingHrSum / movingHrCount)
      : allHrCount > 0
        ? Math.round(allHrSum / allHrCount)
        : null;

  const avgCadence =
    movingCadCount > 0
      ? Math.round(movingCadSum / movingCadCount)
      : allCadCount > 0
        ? Math.round(allCadSum / allCadCount)
        : null;

  const elevGainM = computeSegmentElevGain(normalized.altM, sampleFrom, endIdx);

  return {
    lapIndex,
    distanceM: roundedDistanceM,
    durationSec,
    avgPaceSec,
    avgHr,
    elevGainM,
    avgCadence,
  };
}

/**
 * Memecah stream 1-detik ternormalisasi menjadi split per 1 km (+ sisa jarak terakhir)
 * sebagai fallback ketika sumber data tidak menyediakan lap/split per km.
 */
export function buildKmSplitsFromStream(
  normalized: NormalizedStream,
  options?: KmSplitOptions,
): RawLap[] {
  const n = Math.min(
    normalized.timeSec.length,
    normalized.cumulativeDistanceM.length,
  );
  if (n < 2) {
    return [];
  }

  const splitDistanceM =
    options?.splitDistanceM && options.splitDistanceM > 0
      ? options.splitDistanceM
      : DEFAULT_SPLIT_DISTANCE_M;
  const minResidualDistanceM =
    options?.minResidualDistanceM !== undefined
      ? Math.max(0, options.minResidualDistanceM)
      : DEFAULT_MIN_RESIDUAL_DISTANCE_M;

  const scale =
    options?.targetDistanceM &&
    options.targetDistanceM > 0 &&
    normalized.totalDistanceM > 0
      ? options.targetDistanceM / normalized.totalDistanceM
      : 1;
  const scaledDist =
    scale === 1
      ? normalized.cumulativeDistanceM
      : normalized.cumulativeDistanceM.map((d) => d * scale);

  const totalDist = scaledDist[n - 1];
  if (!Number.isFinite(totalDist) || totalDist <= 0) {
    return [];
  }

  const laps: RawLap[] = [];
  let startIdx = 0;
  let startDist = scaledDist[0];
  let startTime = normalized.timeSec[0];
  let nextBoundary = startDist + splitDistanceM;

  for (let i = 1; i < n; i += 1) {
    const prevDist = scaledDist[i - 1];
    const currDist = scaledDist[i];
    const prevTime = normalized.timeSec[i - 1];
    const currTime = normalized.timeSec[i];

    while (currDist >= nextBoundary) {
      const segDist = currDist - prevDist;
      const frac =
        segDist > 0 ? Math.min(1, Math.max(0, (nextBoundary - prevDist) / segDist)) : 1;
      const crossTime = prevTime + frac * (currTime - prevTime);

      laps.push(
        computeSegmentLap({
          lapIndex: laps.length + 1,
          normalized,
          distanceM: nextBoundary - startDist,
          startTime,
          endTime: crossTime,
          startIdx,
          endIdx: i,
        }),
      );

      startIdx = i - 1;
      startDist = nextBoundary;
      startTime = crossTime;
      nextBoundary += splitDistanceM;
    }
  }

  const remainingDist = totalDist - startDist;
  if (
    (laps.length === 0 && remainingDist > 0) ||
    remainingDist >= minResidualDistanceM
  ) {
    laps.push(
      computeSegmentLap({
        lapIndex: laps.length + 1,
        normalized,
        distanceM: remainingDist,
        startTime,
        endTime: normalized.timeSec[n - 1],
        startIdx,
        endIdx: n - 1,
      }),
    );
  }

  return laps;
}
