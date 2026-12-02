import {
  HrDriftEfResult,
  NormalizedStream,
  ZoneSecondsMap,
} from './types';

const MIN_MOVING_SEC_FOR_DRIFT = 1500; // 25 menit
const WARMUP_MOVING_SEC = 600; // 10 menit
const MIN_HR_COVERAGE_FOR_DRIFT = 0.9;
const MIN_MOVING_SEC_FOR_AEROBIC_EF = 1800; // 30 menit
const DRIFT_DETECTION_THRESHOLD_PCT = 5.0;

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

function round4(v: number): number {
  return Math.round(v * 10000) / 10000;
}

function computeSegmentEf(
  indices: number[],
  gapVelocityMps: Array<number | null>,
  normalized: NormalizedStream,
): number | null {
  let gapSum = 0;
  let hrSum = 0;
  let count = 0;

  for (const idx of indices) {
    const gapV =
      gapVelocityMps[idx] ??
      normalized.velocitySmoothMps[idx] ??
      normalized.velocityRawMps[idx];
    const hr = normalized.hr[idx];
    if (gapV !== null && gapV > 0 && hr !== null && hr > 0) {
      gapSum += gapV;
      hrSum += hr;
      count += 1;
    }
  }

  if (count === 0 || hrSum <= 0) {
    return null;
  }

  const avgGapMpm = (gapSum / count) * 60;
  const avgHr = hrSum / count;
  return avgGapMpm / avgHr;
}

/**
 * HR Drift (Aerobic Decoupling %) & Efficiency Factor (EF):
 * - Hanya dihitung bila moving >= 25 menit dan HR valid >= 90% durasi.
 * - Abaikan 10 menit awal (pemanasan), bagi sisa ke paruh 1 & paruh 2.
 * - EF_k = NGP_k (m/menit) / AvgHR_k (bpm); HR Drift = (EF_1 - EF_2) / EF_1 * 100.
 */
export function computeHrDriftAndEf(
  normalized: NormalizedStream,
  gapVelocityMps: Array<number | null>,
  ngpMps: number | null,
  avgHr: number | null,
  zoneSeconds: ZoneSecondsMap,
): HrDriftEfResult {
  const overallEf =
    ngpMps !== null &&
    ngpMps > 0 &&
    avgHr !== null &&
    avgHr > 0 &&
    normalized.validHrCoverageRatio >= 0.5
      ? round4((ngpMps * 60) / avgHr)
      : null;

  const totalZoneSec =
    zoneSeconds.z1 +
    zoneSeconds.z2 +
    zoneSeconds.z3 +
    zoneSeconds.z4 +
    zoneSeconds.z5;
  const aerobicRatio =
    totalZoneSec > 0 ? (zoneSeconds.z2 + zoneSeconds.z3) / totalZoneSec : 0;

  const isAerobicEfEligible =
    overallEf !== null &&
    normalized.movingSec >= MIN_MOVING_SEC_FOR_AEROBIC_EF &&
    normalized.validHrCoverageRatio >= MIN_HR_COVERAGE_FOR_DRIFT &&
    aerobicRatio >= 0.5;

  if (
    normalized.movingSec < MIN_MOVING_SEC_FOR_DRIFT ||
    normalized.validHrCoverageRatio < MIN_HR_COVERAGE_FOR_DRIFT
  ) {
    return {
      hrDriftPct: null,
      efficiencyFactor: overallEf,
      isAerobicEfEligible,
      driftStartKm: null,
    };
  }

  const movingIndices: number[] = [];
  for (let i = 0; i < normalized.timeSec.length; i += 1) {
    if (normalized.movingMask[i] && normalized.hr[i] !== null) {
      movingIndices.push(i);
    }
  }

  if (movingIndices.length <= WARMUP_MOVING_SEC + 120) {
    return {
      hrDriftPct: null,
      efficiencyFactor: overallEf,
      isAerobicEfEligible,
      driftStartKm: null,
    };
  }

  const steadyIndices = movingIndices.slice(WARMUP_MOVING_SEC);
  const mid = Math.floor(steadyIndices.length / 2);
  const p1Indices = steadyIndices.slice(0, mid);
  const p2Indices = steadyIndices.slice(mid);

  const ef1 = computeSegmentEf(p1Indices, gapVelocityMps, normalized);
  const ef2 = computeSegmentEf(p2Indices, gapVelocityMps, normalized);

  if (ef1 === null || ef2 === null || ef1 <= 0) {
    return {
      hrDriftPct: null,
      efficiencyFactor: overallEf,
      isAerobicEfEligible,
      driftStartKm: null,
    };
  }

  const hrDriftPct = round2(((ef1 - ef2) / ef1) * 100);

  // Cari titik km mulai drift apabila drift >= 5%
  let driftStartKm: number | null = null;
  if (hrDriftPct >= DRIFT_DETECTION_THRESHOLD_PCT) {
    const windowSize = 300; // jendela 5 menit
    for (let start = 0; start + windowSize <= steadyIndices.length; start += 60) {
      const winSlice = steadyIndices.slice(start, start + windowSize);
      const winEf = computeSegmentEf(winSlice, gapVelocityMps, normalized);
      if (winEf !== null) {
        const localDropPct = ((ef1 - winEf) / ef1) * 100;
        if (localDropPct >= DRIFT_DETECTION_THRESHOLD_PCT) {
          const anchorIdx = winSlice[0];
          driftStartKm = round1(
            (normalized.cumulativeDistanceM[anchorIdx] ?? 0) / 1000,
          );
          break;
        }
      }
    }
    if (driftStartKm === null) {
      const midAnchor = p2Indices[0];
      driftStartKm = round1(
        (normalized.cumulativeDistanceM[midAnchor] ?? 0) / 1000,
      );
    }
  }

  return {
    hrDriftPct,
    efficiencyFactor: overallEf,
    isAerobicEfEligible,
    driftStartKm,
  };
}
