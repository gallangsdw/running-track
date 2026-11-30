import { GapNgpResult, NormalizedStream } from './types';

const MIN_GRADE = -0.45;
const MAX_GRADE = 0.45;
const MINETTI_FLAT_COST = 3.6;
const ELEVATION_HYSTERESIS_M = 1.0;

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function clamp(v: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, v));
}

/**
 * Polinomial biaya energi Minetti (2002):
 * C(g) = 155.4g^5 - 30.4g^4 - 43.3g^3 + 46.3g^2 + 19.5g + 3.6
 */
export function minettiEnergyCost(grade: number): number {
  const g = clamp(grade, MIN_GRADE, MAX_GRADE);
  const g2 = g * g;
  const g3 = g2 * g;
  const g4 = g3 * g;
  const g5 = g4 * g;
  return (
    155.4 * g5 -
    30.4 * g4 -
    43.3 * g3 +
    46.3 * g2 +
    19.5 * g +
    MINETTI_FLAT_COST
  );
}

/**
 * Faktor penyesuaian pace pada gradien g: f(g) = C(g) / C(0), dengan C(0) = 3.6.
 */
export function gapAdjustmentFactor(grade: number): number {
  return Math.max(0.45, minettiEnergyCost(grade) / MINETTI_FLAT_COST);
}

function smoothAltitude(altM: Array<number | null>): Array<number | null> {
  const n = altM.length;
  const out: Array<number | null> = new Array(n).fill(null);

  for (let i = 0; i < n; i += 1) {
    if (altM[i] === null) {
      continue;
    }
    let sum = 0;
    let count = 0;
    for (let k = Math.max(0, i - 4); k <= Math.min(n - 1, i + 4); k += 1) {
      if (altM[k] !== null) {
        sum += altM[k]!;
        count += 1;
      }
    }
    out[i] = count > 0 ? sum / count : null;
  }

  return out;
}

export function computeElevationGainLoss(altM: Array<number | null>): {
  elevGainM: number;
  elevLossM: number;
} {
  let elevGainM = 0;
  let elevLossM = 0;
  let anchor: number | null = null;

  for (const val of altM) {
    if (val === null) {
      continue;
    }
    if (anchor === null) {
      anchor = val;
      continue;
    }
    const delta = val - anchor;
    if (delta >= ELEVATION_HYSTERESIS_M) {
      elevGainM += delta;
      anchor = val;
    } else if (delta <= -ELEVATION_HYSTERESIS_M) {
      elevLossM += Math.abs(delta);
      anchor = val;
    }
  }

  return {
    elevGainM: round1(elevGainM),
    elevLossM: round1(elevLossM),
  };
}

/**
 * Menghitung kecepatan GAP per detik dan NGP (4th-power rolling average 30 detik).
 */
export function computeGapAndNgp(normalized: NormalizedStream): GapNgpResult {
  const n = normalized.timeSec.length;
  if (n === 0) {
    return {
      gapVelocityMps: [],
      avgGapPaceSec: null,
      ngpMps: null,
      ngpSec: null,
      elevGainM: 0,
      elevLossM: 0,
    };
  }

  const smoothedAlt = smoothAltitude(normalized.altM);
  const { elevGainM, elevLossM } = computeElevationGainLoss(smoothedAlt);

  const gapVelocityMps: Array<number | null> = new Array(n).fill(null);
  let gapSum = 0;
  let gapCount = 0;

  for (let t = 0; t < n; t += 1) {
    if (!normalized.movingMask[t]) {
      continue;
    }
    const v =
      normalized.velocitySmoothMps[t] ?? normalized.velocityRawMps[t] ?? null;
    if (v === null || v <= 0) {
      continue;
    }

    // Hitung gradien atas jendela min 5 detik / 10m untuk meredam noise elevasi GPS
    let grade = 0;
    const lookbackIdx = Math.max(0, t - 5);
    const dDist =
      normalized.cumulativeDistanceM[t] -
      normalized.cumulativeDistanceM[lookbackIdx];
    const altNow = smoothedAlt[t];
    const altPrev = smoothedAlt[lookbackIdx];
    if (dDist >= 8 && altNow !== null && altPrev !== null) {
      grade = clamp((altNow - altPrev) / dDist, MIN_GRADE, MAX_GRADE);
    }

    const vGap = v * gapAdjustmentFactor(grade);
    gapVelocityMps[t] = vGap;
    gapSum += vGap;
    gapCount += 1;
  }

  if (gapCount === 0) {
    return {
      gapVelocityMps,
      avgGapPaceSec: null,
      ngpMps: null,
      ngpSec: null,
      elevGainM,
      elevLossM,
    };
  }

  const avgGapMps = gapSum / gapCount;
  const avgGapPaceSec = round1(1000 / avgGapMps);

  // NGP: 4th-power mean dari rolling average 30 detik atas nilai GAP moving
  const movingGapSeries: number[] = [];
  for (let t = 0; t < n; t += 1) {
    if (gapVelocityMps[t] !== null) {
      movingGapSeries.push(gapVelocityMps[t]!);
    }
  }

  let ngpMps: number;
  if (movingGapSeries.length < 30) {
    const fourthSum = movingGapSeries.reduce((acc, v) => acc + v ** 4, 0);
    ngpMps = Math.pow(fourthSum / movingGapSeries.length, 0.25);
  } else {
    let rollingSum = 0;
    const rollingAverages: number[] = [];
    for (let i = 0; i < movingGapSeries.length; i += 1) {
      rollingSum += movingGapSeries[i];
      if (i >= 30) {
        rollingSum -= movingGapSeries[i - 30];
      }
      if (i >= 29) {
        rollingAverages.push(rollingSum / 30);
      }
    }
    const fourthMean =
      rollingAverages.reduce((acc, v) => acc + v ** 4, 0) /
      rollingAverages.length;
    ngpMps = Math.pow(fourthMean, 0.25);
  }

  return {
    gapVelocityMps,
    avgGapPaceSec,
    ngpMps,
    ngpSec: round1(1000 / ngpMps),
    elevGainM,
    elevLossM,
  };
}
