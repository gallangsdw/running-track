import { haversineDistanceM } from '../../integrations/ingestion.utils';
import {
  ColumnarStreamFile,
  NormalizedStream,
  RawStreams,
  StreamPreviewPayload,
} from './types';

const MAX_STREAM_SECONDS = 86_400;
const AUTO_PAUSE_SPEED_MPS = 0.5;
const MAX_VELOCITY_GAP_SEC = 5;
const MAX_HR_GAP_SEC = 30;
const MAX_SPATIAL_GAP_SEC = 10;
const PACE_EMA_ALPHA = 0.25;
const MAX_VALID_HR = 240;
const MAX_RUNNING_SPEED_MPS = 15;

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function median(values: number[]): number {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 0) {
    return (sorted[mid - 1] + sorted[mid]) / 2;
  }
  return sorted[mid];
}

function interpolateGaps(
  values: Array<number | null>,
  maxGapSec: number,
  options?: { roundToInt?: boolean; fillLargeGapWith?: number | null },
): Array<number | null> {
  const n = values.length;
  const out = [...values];
  const anchorIndices: number[] = [];

  for (let i = 0; i < n; i += 1) {
    if (out[i] !== null) {
      anchorIndices.push(i);
    }
  }

  if (anchorIndices.length === 0) {
    if (options?.fillLargeGapWith !== undefined) {
      return out.map(() => options.fillLargeGapWith ?? null);
    }
    return out;
  }

  for (let k = 0; k < anchorIndices.length - 1; k += 1) {
    const startIdx = anchorIndices[k];
    const endIdx = anchorIndices[k + 1];
    const gap = endIdx - startIdx;
    if (gap <= 1) {
      continue;
    }

    if (gap <= maxGapSec) {
      const v0 = out[startIdx]!;
      const v1 = out[endIdx]!;
      for (let t = startIdx + 1; t < endIdx; t += 1) {
        const ratio = (t - startIdx) / gap;
        const interpolated = v0 + (v1 - v0) * ratio;
        out[t] = options?.roundToInt
          ? Math.round(interpolated)
          : interpolated;
      }
    } else if (options?.fillLargeGapWith !== undefined) {
      for (let t = startIdx + 1; t < endIdx; t += 1) {
        out[t] = options.fillLargeGapWith;
      }
    }
  }

  if (options?.fillLargeGapWith !== undefined) {
    const first = anchorIndices[0];
    const last = anchorIndices[anchorIndices.length - 1];
    for (let t = 0; t < first; t += 1) {
      out[t] = options.fillLargeGapWith;
    }
    for (let t = last + 1; t < n; t += 1) {
      out[t] = options.fillLargeGapWith;
    }
  }

  return out;
}

export function normalizeStream(
  raw: RawStreams,
  fallbackSummary?: {
    elapsedSec?: number;
    movingSec?: number;
    distanceM?: number;
  },
): NormalizedStream {
  if (!raw.time || raw.time.length === 0) {
    const elapsedSec = Math.max(0, Math.round(fallbackSummary?.elapsedSec ?? 0));
    const movingSec = Math.max(
      0,
      Math.round(fallbackSummary?.movingSec ?? elapsedSec),
    );
    const totalDistanceM = Math.max(0, fallbackSummary?.distanceM ?? 0);
    return {
      timeSec: [],
      lat: [],
      lng: [],
      altM: [],
      velocityRawMps: [],
      velocitySmoothMps: [],
      paceSec: [],
      hr: [],
      cadence: [],
      movingMask: [],
      cumulativeDistanceM: [],
      elapsedSec,
      movingSec,
      totalDistanceM,
      hasHeartRate: false,
      validHrCoverageRatio: 0,
    };
  }

  const baseT = Math.round(raw.time[0]);
  const lastRawT = Math.round(raw.time[raw.time.length - 1]);
  const rawSpan = Math.max(0, lastRawT - baseT);
  const gridLength = Math.min(
    MAX_STREAM_SECONDS,
    Math.max(1, rawSpan + 1),
  );

  const timeSec = Array.from({ length: gridLength }, (_, i) => i);
  const latRaw: Array<number | null> = new Array(gridLength).fill(null);
  const lngRaw: Array<number | null> = new Array(gridLength).fill(null);
  const altRaw: Array<number | null> = new Array(gridLength).fill(null);
  const velInput: Array<number | null> = new Array(gridLength).fill(null);
  const hrRaw: Array<number | null> = new Array(gridLength).fill(null);
  const cadenceRaw: Array<number | null> = new Array(gridLength).fill(null);

  for (let i = 0; i < raw.time.length; i += 1) {
    const idx = Math.round(raw.time[i]) - baseT;
    if (idx < 0 || idx >= gridLength) {
      continue;
    }

    const coord = raw.latlng?.[i];
    if (
      coord &&
      Number.isFinite(coord[0]) &&
      Number.isFinite(coord[1]) &&
      Math.abs(coord[0]) <= 90 &&
      Math.abs(coord[1]) <= 180
    ) {
      latRaw[idx] = coord[0];
      lngRaw[idx] = coord[1];
    }

    const alt = raw.altitude?.[i];
    if (alt !== null && alt !== undefined && Number.isFinite(alt)) {
      altRaw[idx] = alt;
    }

    const vel = raw.velocity?.[i];
    if (
      vel !== null &&
      vel !== undefined &&
      Number.isFinite(vel) &&
      vel >= 0
    ) {
      velInput[idx] = Math.min(MAX_RUNNING_SPEED_MPS, vel);
    }

    const hr = raw.heartrate?.[i];
    if (
      hr !== null &&
      hr !== undefined &&
      Number.isFinite(hr) &&
      hr > 0 &&
      hr <= MAX_VALID_HR
    ) {
      hrRaw[idx] = Math.round(hr);
    }

    const cad = raw.cadence?.[i];
    if (cad !== null && cad !== undefined && Number.isFinite(cad) && cad > 0) {
      cadenceRaw[idx] = Math.round(cad);
    }
  }

  const lat = interpolateGaps(latRaw, MAX_SPATIAL_GAP_SEC);
  const lng = interpolateGaps(lngRaw, MAX_SPATIAL_GAP_SEC);
  const altM = interpolateGaps(altRaw, MAX_SPATIAL_GAP_SEC).map((v) =>
    v !== null ? round1(v) : null,
  );

  // Derive velocity from GPS coordinates if velocity stream is empty
  const hasVelocitySamples = velInput.some((v) => v !== null);
  if (!hasVelocitySamples) {
    let prevValidIdx: number | null = null;
    for (let t = 0; t < gridLength; t += 1) {
      if (lat[t] !== null && lng[t] !== null) {
        if (prevValidIdx !== null) {
          const dt = t - prevValidIdx;
          if (dt > 0 && dt <= MAX_SPATIAL_GAP_SEC) {
            const dist = haversineDistanceM(
              lat[prevValidIdx]!,
              lng[prevValidIdx]!,
              lat[t]!,
              lng[t]!,
            );
            velInput[t] = Math.min(MAX_RUNNING_SPEED_MPS, dist / dt);
          }
        } else {
          velInput[t] = 0;
        }
        prevValidIdx = t;
      }
    }
  }

  // Velocity interpolation for gaps <= 5s; gaps > 5s are pauses (0 m/s)
  const velocityRawMps = interpolateGaps(velInput, MAX_VELOCITY_GAP_SEC, {
    fillLargeGapWith: 0,
  });

  // Auto-pause mask: speed >= 0.5 m/s
  const movingMask = velocityRawMps.map(
    (v) => v !== null && v >= AUTO_PAUSE_SPEED_MPS,
  );

  // HR linear interpolation for gaps <= 30s; gaps > 30s remain null
  const hr = interpolateGaps(hrRaw, MAX_HR_GAP_SEC, { roundToInt: true });

  // Cadence interpolation for gaps <= 5s
  const cadence = interpolateGaps(cadenceRaw, MAX_VELOCITY_GAP_SEC, {
    roundToInt: true,
  });

  // Pace smoothing: 5s centered rolling median + EMA (alpha = 0.25) per moving segment
  const medianVel: Array<number | null> = new Array(gridLength).fill(null);
  for (let t = 0; t < gridLength; t += 1) {
    if (!movingMask[t]) {
      continue;
    }
    const windowVals: number[] = [];
    for (let k = Math.max(0, t - 2); k <= Math.min(gridLength - 1, t + 2); k += 1) {
      if (movingMask[k] && velocityRawMps[k] !== null) {
        windowVals.push(velocityRawMps[k]!);
      }
    }
    if (windowVals.length > 0) {
      medianVel[t] = median(windowVals);
    }
  }

  const velocitySmoothMps: Array<number | null> = new Array(gridLength).fill(null);
  let emaPrev: number | null = null;
  for (let t = 0; t < gridLength; t += 1) {
    const vMed = medianVel[t];
    if (!movingMask[t] || vMed === null) {
      emaPrev = null;
      velocitySmoothMps[t] = movingMask[t] ? null : 0;
      continue;
    }
    emaPrev =
      emaPrev === null
        ? vMed
        : PACE_EMA_ALPHA * vMed + (1 - PACE_EMA_ALPHA) * emaPrev;
    velocitySmoothMps[t] = emaPrev;
  }

  const paceSec: Array<number | null> = velocitySmoothMps.map((v, idx) => {
    if (!movingMask[idx] || v === null || v < AUTO_PAUSE_SPEED_MPS) {
      return null;
    }
    return round1(1000 / v);
  });

  // Cumulative distance on 1s grid
  const cumulativeDistanceM: number[] = new Array(gridLength).fill(0);
  for (let t = 1; t < gridLength; t += 1) {
    const step = movingMask[t] ? (velocityRawMps[t] ?? 0) : 0;
    cumulativeDistanceM[t] = cumulativeDistanceM[t - 1] + step;
  }

  const movingSec = movingMask.reduce((acc, moving) => acc + (moving ? 1 : 0), 0);
  const validHrMovingCount = movingMask.reduce(
    (acc, moving, idx) => acc + (moving && hr[idx] !== null ? 1 : 0),
    0,
  );
  const validHrTotalCount = hr.reduce<number>(
    (acc, val) => acc + (val !== null ? 1 : 0),
    0,
  );

  const hasHeartRate = validHrTotalCount > 0;
  const validHrCoverageRatio =
    movingSec > 0
      ? validHrMovingCount / movingSec
      : gridLength > 0
        ? validHrTotalCount / gridLength
        : 0;

  return {
    timeSec,
    lat,
    lng,
    altM,
    velocityRawMps,
    velocitySmoothMps,
    paceSec,
    hr,
    cadence,
    movingMask,
    cumulativeDistanceM,
    elapsedSec: gridLength,
    movingSec,
    totalDistanceM: cumulativeDistanceM[gridLength - 1] ?? 0,
    hasHeartRate,
    validHrCoverageRatio,
  };
}

export function toColumnarStream(normalized: NormalizedStream): ColumnarStreamFile {
  return {
    v: 1,
    sampleRateHz: 1,
    time: normalized.timeSec,
    lat: normalized.lat,
    lng: normalized.lng,
    alt: normalized.altM,
    paceSec: normalized.paceSec,
    hr: normalized.hr,
    cadence: normalized.cadence,
  };
}

/**
 * Largest-Triangle-Three-Buckets (LTTB) untuk 1 seri numerik.
 */
export function lttbSelectIndices(
  x: number[],
  y: Array<number | null>,
  threshold: number,
): number[] {
  const n = x.length;
  if (n === 0 || threshold <= 0) {
    return [];
  }
  if (threshold >= n) {
    return Array.from({ length: n }, (_, i) => i);
  }
  if (threshold === 1) {
    return [0];
  }
  if (threshold === 2) {
    return [0, n - 1];
  }

  const filledY = fillNullsForLttb(y);
  const sampled: number[] = [0];
  const every = (n - 2) / (threshold - 2);
  let a = 0;

  for (let i = 0; i < threshold - 2; i += 1) {
    const avgRangeStart = Math.min(n - 1, Math.floor((i + 1) * every) + 1);
    const avgRangeEnd = Math.min(n, Math.floor((i + 2) * every) + 1);

    let avgX = 0;
    let avgY = 0;
    const avgCount = Math.max(1, avgRangeEnd - avgRangeStart);
    for (let j = avgRangeStart; j < avgRangeEnd; j += 1) {
      avgX += x[j];
      avgY += filledY[j];
    }
    avgX /= avgCount;
    avgY /= avgCount;

    const rangeOffs = Math.floor(i * every) + 1;
    const rangeTo = Math.min(n - 1, Math.floor((i + 1) * every) + 1);

    const pointAX = x[a];
    const pointAY = filledY[a];
    let maxArea = -1;
    let nextA = rangeOffs;

    for (let j = rangeOffs; j < rangeTo; j += 1) {
      const area =
        Math.abs(
          (pointAX - avgX) * (filledY[j] - pointAY) -
            (pointAX - x[j]) * (avgY - pointAY),
        ) * 0.5;
      if (area > maxArea) {
        maxArea = area;
        nextA = j;
      }
    }

    sampled.push(nextA);
    a = nextA;
  }

  sampled.push(n - 1);
  return sampled;
}

function fillNullsForLttb(series: Array<number | null>): number[] {
  const n = series.length;
  const filled = new Array<number>(n).fill(0);
  let lastValid: number | null = null;
  for (let i = 0; i < n; i += 1) {
    if (series[i] !== null && Number.isFinite(series[i])) {
      lastValid = series[i]!;
      filled[i] = lastValid;
    } else if (lastValid !== null) {
      filled[i] = lastValid;
    }
  }
  let nextValid: number | null = null;
  for (let i = n - 1; i >= 0; i -= 1) {
    if (series[i] !== null && Number.isFinite(series[i])) {
      nextValid = series[i]!;
    } else if (series[i] === null && filled[i] === 0 && nextValid !== null) {
      filled[i] = nextValid;
    }
  }
  return filled;
}

function normalizeSeriesForMultiLttb(series: Array<number | null>): number[] | null {
  let hasValid = false;
  let min = Infinity;
  let max = -Infinity;

  for (const val of series) {
    if (val !== null && Number.isFinite(val)) {
      hasValid = true;
      if (val < min) min = val;
      if (val > max) max = val;
    }
  }

  if (!hasValid) {
    return null;
  }

  const filled = fillNullsForLttb(series);
  const span = max - min;
  if (span <= 0) {
    return filled.map(() => 0);
  }
  return filled.map((v) => (v - min) / span);
}

/**
 * Multi-series synchronized LTTB: memilih indeks yang memaksimalkan jumlah luas
 * segitiga ternormalisasi across pace, HR, dan altitude sehingga seluruh seri
 * preview mobile berbagi timestamp yang identik dan <= maxPoints (450).
 */
export function buildLttbStreamPreview(
  stream: NormalizedStream | ColumnarStreamFile,
  maxPoints = 450,
): StreamPreviewPayload {
  const timeSec = 'timeSec' in stream ? stream.timeSec : stream.time;
  const paceSec = stream.paceSec;
  const hr = stream.hr;
  const altM = 'altM' in stream ? stream.altM : stream.alt;
  const lat = stream.lat;
  const lng = stream.lng;

  const n = timeSec.length;
  if (n <= maxPoints || maxPoints <= 2) {
    const indices =
      n <= maxPoints
        ? Array.from({ length: n }, (_, i) => i)
        : maxPoints === 1
          ? [0]
          : [0, n - 1];
    return slicePreviewByIndices(
      indices,
      timeSec,
      paceSec,
      hr,
      altM,
      lat,
      lng,
    );
  }

  const normalizedChannels = [
    normalizeSeriesForMultiLttb(paceSec),
    normalizeSeriesForMultiLttb(hr),
    normalizeSeriesForMultiLttb(altM),
  ].filter((c): c is number[] => c !== null);

  if (normalizedChannels.length === 0) {
    const indices = lttbSelectIndices(
      timeSec,
      timeSec.map((t) => t),
      maxPoints,
    );
    return slicePreviewByIndices(
      indices,
      timeSec,
      paceSec,
      hr,
      altM,
      lat,
      lng,
    );
  }

  const sampled: number[] = [0];
  const every = (n - 2) / (maxPoints - 2);
  let a = 0;

  for (let i = 0; i < maxPoints - 2; i += 1) {
    const avgRangeStart = Math.min(n - 1, Math.floor((i + 1) * every) + 1);
    const avgRangeEnd = Math.min(n, Math.floor((i + 2) * every) + 1);
    const avgCount = Math.max(1, avgRangeEnd - avgRangeStart);

    let avgX = 0;
    for (let j = avgRangeStart; j < avgRangeEnd; j += 1) {
      avgX += timeSec[j];
    }
    avgX /= avgCount;

    const avgYPerChannel = normalizedChannels.map((channel) => {
      let sum = 0;
      for (let j = avgRangeStart; j < avgRangeEnd; j += 1) {
        sum += channel[j];
      }
      return sum / avgCount;
    });

    const rangeOffs = Math.floor(i * every) + 1;
    const rangeTo = Math.min(n - 1, Math.floor((i + 1) * every) + 1);

    const pointAX = timeSec[a];
    let maxScore = -1;
    let nextA = rangeOffs;

    for (let j = rangeOffs; j < rangeTo; j += 1) {
      let totalArea = 0;
      for (let c = 0; c < normalizedChannels.length; c += 1) {
        const channel = normalizedChannels[c];
        const pointAY = channel[a];
        const avgY = avgYPerChannel[c];
        totalArea +=
          Math.abs(
            (pointAX - avgX) * (channel[j] - pointAY) -
              (pointAX - timeSec[j]) * (avgY - pointAY),
          ) * 0.5;
      }
      if (totalArea > maxScore) {
        maxScore = totalArea;
        nextA = j;
      }
    }

    sampled.push(nextA);
    a = nextA;
  }

  sampled.push(n - 1);

  return slicePreviewByIndices(
    sampled,
    timeSec,
    paceSec,
    hr,
    altM,
    lat,
    lng,
  );
}

function slicePreviewByIndices(
  indices: number[],
  timeSec: number[],
  paceSec: Array<number | null>,
  hr: Array<number | null>,
  altM: Array<number | null>,
  lat: Array<number | null>,
  lng: Array<number | null>,
): StreamPreviewPayload {
  return {
    sampleCount: indices.length,
    timeSec: indices.map((i) => timeSec[i]),
    paceSec: indices.map((i) => paceSec[i] ?? null),
    hr: indices.map((i) => hr[i] ?? null),
    altM: indices.map((i) => altM[i] ?? null),
    lat: indices.map((i) => lat[i] ?? null),
    lng: indices.map((i) => lng[i] ?? null),
  };
}
