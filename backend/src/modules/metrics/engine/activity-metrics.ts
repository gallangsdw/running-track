import { RawActivityPayload } from '../../integrations/providers/data-provider.interface';
import { computeGapAndNgp } from './gap-ngp';
import { computeHrDriftAndEf } from './hr-drift-ef';
import { detectPersonalBests } from './pb-detector';
import { computeRecoveryHours } from './recovery-readiness';
import {
  buildLttbStreamPreview,
  normalizeStream,
  toColumnarStream,
} from './stream-normalizer';
import { computeHrTssAndTrimp, computeRtss } from './training-load';
import {
  ActivityMetricsResult,
  UserMetricsConfig,
  ZoneSecondsMap,
} from './types';
import { computeZoneSeconds, resolveZoneBoundaries } from './zones';

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function classifySingleVelocityToZone(
  velocityMps: number,
  boundaries: ReturnType<typeof resolveZoneBoundaries>,
): keyof ZoneSecondsMap {
  for (let i = 0; i < boundaries.paceZones.length - 1; i += 1) {
    const z = boundaries.paceZones[i];
    if (z.maxVelocityMps !== null && velocityMps < z.maxVelocityMps) {
      return z.zone;
    }
  }
  return 'z5';
}

export function analyzeActivityMetrics(
  payload: RawActivityPayload,
  config: UserMetricsConfig,
): ActivityMetricsResult {
  const hasStreamPoints = payload.streams.time.length > 0;
  const normalized = normalizeStream(payload.streams, {
    elapsedSec: payload.elapsedSec,
    movingSec: payload.movingSec,
    distanceM: payload.distanceM,
  });

  const elapsedSec = Math.max(
    1,
    Math.round(
      payload.elapsedSec > 0 ? payload.elapsedSec : normalized.elapsedSec,
    ),
  );
  const movingSec = Math.max(
    1,
    Math.round(
      hasStreamPoints && normalized.movingSec > 0
        ? normalized.movingSec
        : payload.movingSec > 0
          ? payload.movingSec
          : elapsedSec,
    ),
  );
  const distanceM =
    payload.distanceM > 0 ? payload.distanceM : normalized.totalDistanceM;

  const avgPaceSec =
    distanceM > 0 ? round1((movingSec / distanceM) * 1000) : null;

  const boundaries = resolveZoneBoundaries(config);

  if (!hasStreamPoints) {
    // Fallback untuk aktivitas tanpa stream per detik
    const avgVelocityMps = distanceM > 0 ? distanceM / movingSec : 0;
    const zoneSeconds: ZoneSecondsMap = { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
    if (avgVelocityMps > 0) {
      const zoneKey = classifySingleVelocityToZone(avgVelocityMps, boundaries);
      zoneSeconds[zoneKey] = movingSec;
    }
    const { intensityFactor, rtss } = computeRtss(
      movingSec,
      avgVelocityMps,
      boundaries.thresholdVelocityMps,
    );
    const hasHr = Boolean(payload.hasHeartRate && payload.avgHr);
    const z4PlusZ5Min = (zoneSeconds.z4 + zoneSeconds.z5) / 60;
    const recoveryHours = computeRecoveryHours({
      load: rtss,
      z4PlusZ5Min,
    });

    const columnarStream = toColumnarStream(normalized);
    const streamPreview = buildLttbStreamPreview(columnarStream, 450);

    return {
      normalized,
      columnarStream,
      streamPreview,
      elapsedSec,
      movingSec,
      distanceM,
      avgPaceSec,
      gapSec: avgPaceSec,
      ngpSec: avgPaceSec,
      ngpMps: avgVelocityMps > 0 ? avgVelocityMps : null,
      intensityFactor: intensityFactor > 0 ? intensityFactor : null,
      avgHr: payload.avgHr ? Math.round(payload.avgHr) : null,
      maxHr: payload.maxHr ? Math.round(payload.maxHr) : null,
      avgCadence: payload.avgCadence ? Math.round(payload.avgCadence) : null,
      elevGainM: payload.elevationGainM ?? null,
      rtss,
      hrtss: null,
      hrDriftPct: null,
      efficiencyFactor:
        avgVelocityMps > 0 && payload.avgHr
          ? Math.round(((avgVelocityMps * 60) / payload.avgHr) * 10000) / 10000
          : null,
      isAerobicEfEligible: false,
      driftStartKm: null,
      zoneSeconds,
      boundaries,
      isEstimated: !hasHr || config.zoneModel === 'hr_zones',
      recoveryHours,
      detectedPbs: [],
    };
  }

  const gapNgp = computeGapAndNgp(normalized);
  const ngpMps =
    gapNgp.ngpMps ?? (distanceM > 0 ? distanceM / movingSec : 0);

  const zoneResult = computeZoneSeconds(normalized, config);
  const { intensityFactor, rtss } = computeRtss(
    movingSec,
    ngpMps,
    zoneResult.boundaries.thresholdVelocityMps,
  );

  // Hitung avgHr, maxHr, avgCadence dari stream moving atau payload fallback
  let hrSum = 0;
  let hrCount = 0;
  let maxHrStream = 0;
  let cadSum = 0;
  let cadCount = 0;

  for (let t = 0; t < normalized.timeSec.length; t += 1) {
    if (!normalized.movingMask[t]) {
      continue;
    }
    const h = normalized.hr[t];
    if (h !== null && h > 0) {
      hrSum += h;
      hrCount += 1;
      if (h > maxHrStream) maxHrStream = h;
    }
    const c = normalized.cadence[t];
    if (c !== null && c > 0) {
      cadSum += c;
      cadCount += 1;
    }
  }

  const avgHr =
    hrCount > 0
      ? Math.round(hrSum / hrCount)
      : payload.avgHr
        ? Math.round(payload.avgHr)
        : null;
  const maxHr =
    maxHrStream > 0
      ? Math.round(maxHrStream)
      : payload.maxHr
        ? Math.round(payload.maxHr)
        : null;
  const avgCadence =
    cadCount > 0
      ? Math.round(cadSum / cadCount)
      : payload.avgCadence
        ? Math.round(payload.avgCadence)
        : null;

  const hrTssResult = computeHrTssAndTrimp(
    normalized.hr,
    normalized.movingMask,
    {
      restingHr: zoneResult.boundaries.restingHr,
      hrMax: zoneResult.boundaries.hrMax,
      lthr: zoneResult.boundaries.lthr,
      sex: config.sexForTrimp,
    },
  );

  const driftEf = computeHrDriftAndEf(
    normalized,
    gapNgp.gapVelocityMps,
    ngpMps > 0 ? ngpMps : null,
    avgHr,
    zoneResult.zoneSeconds,
  );

  const z4PlusZ5Min =
    (zoneResult.zoneSeconds.z4 + zoneResult.zoneSeconds.z5) / 60;
  const recoveryHours = computeRecoveryHours({
    load: rtss,
    z4PlusZ5Min,
    hrDriftPct: driftEf.hrDriftPct,
  });

  // Skalakan jarak kumulatif bila total jarak stream berbeda sedikit dengan payload summary
  const pbDistances =
    normalized.totalDistanceM > 0 && distanceM > 0
      ? normalized.cumulativeDistanceM.map(
          (d) => (d / normalized.totalDistanceM) * distanceM,
        )
      : normalized.cumulativeDistanceM;

  const detectedPbs = detectPersonalBests(normalized.timeSec, pbDistances);

  const isEstimated =
    !normalized.hasHeartRate || zoneResult.usedPaceFallback;

  const columnarStream = toColumnarStream(normalized);
  const streamPreview = buildLttbStreamPreview(columnarStream, 450);

  return {
    normalized,
    columnarStream,
    streamPreview,
    elapsedSec,
    movingSec,
    distanceM,
    avgPaceSec,
    gapSec: gapNgp.avgGapPaceSec ?? avgPaceSec,
    ngpSec: gapNgp.ngpSec ?? avgPaceSec,
    ngpMps: ngpMps > 0 ? ngpMps : null,
    intensityFactor: intensityFactor > 0 ? intensityFactor : null,
    avgHr,
    maxHr,
    avgCadence,
    elevGainM:
      gapNgp.elevGainM > 0
        ? gapNgp.elevGainM
        : (payload.elevationGainM ?? gapNgp.elevGainM),
    rtss,
    hrtss: hrTssResult?.hrTss ?? null,
    hrDriftPct: driftEf.hrDriftPct,
    efficiencyFactor: driftEf.efficiencyFactor,
    isAerobicEfEligible: driftEf.isAerobicEfEligible,
    driftStartKm: driftEf.driftStartKm,
    zoneSeconds: zoneResult.zoneSeconds,
    boundaries: zoneResult.boundaries,
    isEstimated,
    recoveryHours,
    detectedPbs,
  };
}
