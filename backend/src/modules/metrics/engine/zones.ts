import {
  HrZoneKey,
  HrZoneMethod,
  HrZoneRange,
  NormalizedStream,
  PaceZoneRange,
  UserMetricsConfig,
  ZoneBoundaries,
  ZoneClassificationResult,
  ZoneKey,
  ZoneSecondsMap,
} from './types';

export const DEFAULT_THRESHOLD_PACE_SEC = 300; // 5:00 /km
export const DEFAULT_LTHR = 170;
export const DEFAULT_HR_MAX = 190;
export const DEFAULT_RESTING_HR = 60;

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

/**
 * Persamaan Daniels–Gilbert:
 * VO2(v_mpm) = -4.60 + 0.182258 * v + 0.000104 * v^2
 * %VO2max(t_min) = 0.8 + 0.1894393 * exp(-0.012778 * t) + 0.2989558 * exp(-0.1932605 * t)
 */
export function calculateVdotFromRace(distanceM: number, timeSec: number): number {
  if (distanceM <= 0 || timeSec <= 0) {
    return 45;
  }
  const timeMin = timeSec / 60;
  const vMpm = distanceM / timeMin;
  const vo2 = -4.6 + 0.182258 * vMpm + 0.000104 * vMpm * vMpm;
  const pctVo2Max =
    0.8 +
    0.1894393 * Math.exp(-0.012778 * timeMin) +
    0.2989558 * Math.exp(-0.1932605 * timeMin);

  if (pctVo2Max <= 0) {
    return 45;
  }
  return Math.min(85, Math.max(20, round2(vo2 / pctVo2Max)));
}

/**
 * Invers persamaan VO2(v_mpm) untuk mencari kecepatan (m/detik) pada fraksi %VO2max tertentu.
 */
export function velocityAtVdotIntensityMps(
  vdot: number,
  pctVo2max: number,
): number {
  const targetVo2 = Math.max(10, vdot * pctVo2max);
  const a = 0.000104;
  const b = 0.182258;
  const c = -4.6 - targetVo2;
  const discriminant = Math.max(0, b * b - 4 * a * c);
  const vMpm = (-b + Math.sqrt(discriminant)) / (2 * a);
  return Math.max(1.0, vMpm / 60);
}

/**
 * Rumus Riegel untuk konversi performa antar jarak:
 * T2 = T1 * (D2 / D1)^1.06
 */
export function riegelPredictTimeSec(
  d1M: number,
  t1Sec: number,
  d2M: number,
): number {
  if (d1M <= 0 || t1Sec <= 0 || d2M <= 0) {
    return 0;
  }
  return t1Sec * Math.pow(d2M / d1M, 1.06);
}

function buildPaceZonesFromCutoffs(
  cutoffsMps: [number, number, number, number],
  labels: [string, string, string, string, string],
): PaceZoneRange[] {
  const [c1, c2, c3, c4] = cutoffsMps;
  const toPace = (v: number): number => round1(1000 / Math.max(0.5, v));

  return [
    {
      zone: 'z1',
      label: labels[0],
      minVelocityMps: 0,
      maxVelocityMps: round2(c1),
      minPaceSecPerKm: toPace(c1),
      maxPaceSecPerKm: null,
    },
    {
      zone: 'z2',
      label: labels[1],
      minVelocityMps: round2(c1),
      maxVelocityMps: round2(c2),
      minPaceSecPerKm: toPace(c2),
      maxPaceSecPerKm: toPace(c1),
    },
    {
      zone: 'z3',
      label: labels[2],
      minVelocityMps: round2(c2),
      maxVelocityMps: round2(c3),
      minPaceSecPerKm: toPace(c3),
      maxPaceSecPerKm: toPace(c2),
    },
    {
      zone: 'z4',
      label: labels[3],
      minVelocityMps: round2(c3),
      maxVelocityMps: round2(c4),
      minPaceSecPerKm: toPace(c4),
      maxPaceSecPerKm: toPace(c3),
    },
    {
      zone: 'z5',
      label: labels[4],
      minVelocityMps: round2(c4),
      maxVelocityMps: null,
      minPaceSecPerKm: null,
      maxPaceSecPerKm: toPace(c4),
    },
  ];
}

function buildHrZones(
  method: HrZoneMethod,
  lthr: number,
  hrMax: number,
  restingHr: number,
): HrZoneRange[] {
  if (method === 'karvonen_hrr') {
    const hrr = Math.max(40, hrMax - restingHr);
    const c1 = Math.round(restingHr + 0.6 * hrr);
    const c2 = Math.round(restingHr + 0.7 * hrr);
    const c3 = Math.round(restingHr + 0.8 * hrr);
    const c4 = Math.round(restingHr + 0.9 * hrr);

    return [
      { zone: 'z1', label: 'Z1 Recovery', minHr: 0, maxHr: c1 - 1 },
      { zone: 'z2', label: 'Z2 Aerobic', minHr: c1, maxHr: c2 - 1 },
      { zone: 'z3', label: 'Z3 Tempo', minHr: c2, maxHr: c3 - 1 },
      { zone: 'z4', label: 'Z4 Threshold', minHr: c3, maxHr: c4 - 1 },
      { zone: 'z5', label: 'Z5 VO2max', minHr: c4, maxHr: null },
    ];
  }

  // Friel % LTHR 7 zona penuh: <85%, 85-89%, 90-94%, 95-99%, 100-102%, 103-106%, >=107%
  const c1 = Math.round(lthr * 0.85);
  const c2 = Math.round(lthr * 0.9);
  const c3 = Math.round(lthr * 0.95);
  const c4 = Math.round(lthr);
  const c5a = Math.round(lthr * 1.03);
  const c5b = Math.round(lthr * 1.07);

  return [
    { zone: 'z1', label: 'Z1 Recovery', minHr: 0, maxHr: c1 - 1 },
    { zone: 'z2', label: 'Z2 Aerobic', minHr: c1, maxHr: c2 - 1 },
    { zone: 'z3', label: 'Z3 Tempo', minHr: c2, maxHr: c3 - 1 },
    { zone: 'z4', label: 'Z4 Sub-Threshold', minHr: c3, maxHr: c4 - 1 },
    { zone: 'z5a', label: 'Z5a Super-Threshold', minHr: c4, maxHr: c5a - 1 },
    { zone: 'z5b', label: 'Z5b VO2max', minHr: c5a, maxHr: c5b - 1 },
    { zone: 'z5c', label: 'Z5c Anaerobic', minHr: c5b, maxHr: null },
  ];
}

export function resolveZoneBoundaries(
  config: UserMetricsConfig,
): ZoneBoundaries {
  const baseThresholdPaceSec =
    config.thresholdPaceSec && config.thresholdPaceSec > 120
      ? config.thresholdPaceSec
      : DEFAULT_THRESHOLD_PACE_SEC;

  const lthr =
    config.lthr && config.lthr > 80 ? Math.round(config.lthr) : DEFAULT_LTHR;
  const hrMax =
    config.hrMax && config.hrMax > lthr
      ? Math.round(config.hrMax)
      : Math.max(DEFAULT_HR_MAX, lthr + 15);
  const restingHr =
    config.restingHr && config.restingHr > 30
      ? Math.round(config.restingHr)
      : DEFAULT_RESTING_HR;

  const hrMethod: HrZoneMethod =
    config.hrZoneMethod === 'karvonen_hrr' ||
    (!config.lthr && Boolean(config.hrMax))
      ? 'karvonen_hrr'
      : 'friel_lthr';

  const hrZones = buildHrZones(hrMethod, lthr, hrMax, restingHr);

  if (config.zoneModel === 'daniels_vdot') {
    const vdot =
      config.vdot && config.vdot >= 20
        ? Number(config.vdot)
        : config.targetRaceDistanceM && config.targetRaceTimeSec
          ? calculateVdotFromRace(
              config.targetRaceDistanceM,
              config.targetRaceTimeSec,
            )
          : calculateVdotFromRace(
              (3600 / baseThresholdPaceSec) * 1000,
              3600,
            );

    const vT = velocityAtVdotIntensityMps(vdot, 0.88);
    const cutoffs: [number, number, number, number] = [
      velocityAtVdotIntensityMps(vdot, 0.65),
      velocityAtVdotIntensityMps(vdot, 0.79),
      velocityAtVdotIntensityMps(vdot, 0.84),
      velocityAtVdotIntensityMps(vdot, 0.91),
    ];

    return {
      model: 'daniels_vdot',
      thresholdVelocityMps: vT,
      thresholdPaceSec: round1(1000 / vT),
      vdot: round2(vdot),
      lthr,
      hrMax,
      restingHr,
      hrMethod,
      paceZones: buildPaceZonesFromCutoffs(cutoffs, [
        'Z1 Easy (E Low)',
        'Z2 Easy (E)',
        'Z3 Marathon (M)',
        'Z4 Threshold (T)',
        'Z5 Interval / Rep (I/R)',
      ]),
      hrZones,
    };
  }

  if (config.zoneModel === 'event_based') {
    let vT = 1000 / baseThresholdPaceSec;
    if (
      config.targetRaceDistanceM &&
      config.targetRaceDistanceM > 0 &&
      config.targetRaceTimeSec &&
      config.targetRaceTimeSec > 0
    ) {
      // Kecepatan ekuivalen 60 menit (threshold) via Riegel
      const dist60MinM =
        config.targetRaceDistanceM *
        Math.pow(3600 / config.targetRaceTimeSec, 1 / 1.06);
      vT = Math.max(1.0, dist60MinM / 3600);
    }

    const cutoffs: [number, number, number, number] = [
      vT * 0.78,
      vT * 0.87,
      vT * 0.95,
      vT * 1.03,
    ];

    return {
      model: 'event_based',
      thresholdVelocityMps: vT,
      thresholdPaceSec: round1(1000 / vT),
      vdot: null,
      lthr,
      hrMax,
      restingHr,
      hrMethod,
      paceZones: buildPaceZonesFromCutoffs(cutoffs, [
        'Z1 Santai sekali',
        'Z2 Santai (Easy)',
        'Z3 Sedang (Tempo)',
        'Z4 Threshold',
        'Z5 VO2max',
      ]),
      hrZones,
    };
  }

  // 'threshold_pace' (opsi lanjutan) atau basis pace pendamping untuk 'hr_zones' (default)
  const vT = 1000 / baseThresholdPaceSec;
  const cutoffs: [number, number, number, number] = [
    vT * 0.78,
    vT * 0.87,
    vT * 0.95,
    vT * 1.03,
  ];

  return {
    model: config.zoneModel,
    thresholdVelocityMps: vT,
    thresholdPaceSec: round1(baseThresholdPaceSec),
    vdot: config.vdot ? Number(config.vdot) : null,
    lthr,
    hrMax,
    restingHr,
    hrMethod,
    paceZones: buildPaceZonesFromCutoffs(cutoffs, [
      'Z1 Santai sekali',
      'Z2 Santai (Easy)',
      'Z3 Sedang (Tempo)',
      'Z4 Threshold',
      'Z5 VO2max',
    ]),
    hrZones,
  };
}

function classifyVelocityZone(
  velocityMps: number,
  paceZones: PaceZoneRange[],
): ZoneKey {
  for (let i = 0; i < paceZones.length - 1; i += 1) {
    const z = paceZones[i];
    if (z.maxVelocityMps !== null && velocityMps < z.maxVelocityMps) {
      return z.zone;
    }
  }
  return 'z5';
}

function classifyHrZone(hr: number, hrZones: HrZoneRange[]): HrZoneKey {
  for (let i = 0; i < hrZones.length - 1; i += 1) {
    const z = hrZones[i];
    if (z.maxHr !== null && hr <= z.maxHr) {
      return z.zone;
    }
  }
  return hrZones[hrZones.length - 1]?.zone ?? 'z5';
}

export function computeZoneSeconds(
  normalized: NormalizedStream,
  config: UserMetricsConfig,
): ZoneClassificationResult {
  const boundaries = resolveZoneBoundaries(config);
  const baseBuckets: Record<'z1' | 'z2' | 'z3' | 'z4' | 'z5' | 'z5a' | 'z5b' | 'z5c', number> = {
    z1: 0,
    z2: 0,
    z3: 0,
    z4: 0,
    z5: 0,
    z5a: 0,
    z5b: 0,
    z5c: 0,
  };

  const wantsHrZones = config.zoneModel === 'hr_zones';
  const canUseHrZones =
    wantsHrZones &&
    normalized.hasHeartRate &&
    normalized.validHrCoverageRatio >= 0.5;
  const usedPaceFallback = wantsHrZones && !canUseHrZones;
  const useFriel7Zones =
    canUseHrZones && boundaries.hrMethod === 'friel_lthr';

  for (let t = 0; t < normalized.timeSec.length; t += 1) {
    if (!normalized.movingMask[t]) {
      continue;
    }

    if (canUseHrZones) {
      const hrVal = normalized.hr[t];
      if (hrVal !== null) {
        const zone = classifyHrZone(hrVal, boundaries.hrZones);
        baseBuckets[zone] += 1;
        continue;
      }
    }

    const vel =
      normalized.velocitySmoothMps[t] ?? normalized.velocityRawMps[t] ?? 0;
    if (vel > 0) {
      const zone = classifyVelocityZone(vel, boundaries.paceZones);
      if (useFriel7Zones && zone === 'z5') {
        baseBuckets.z5a += 1;
      } else {
        baseBuckets[zone] += 1;
      }
    }
  }

  const zoneSeconds: ZoneSecondsMap = useFriel7Zones
    ? {
        z1: baseBuckets.z1,
        z2: baseBuckets.z2,
        z3: baseBuckets.z3,
        z4: baseBuckets.z4,
        z5: baseBuckets.z5a + baseBuckets.z5b + baseBuckets.z5c,
        z5a: baseBuckets.z5a,
        z5b: baseBuckets.z5b,
        z5c: baseBuckets.z5c,
      }
    : {
        z1: baseBuckets.z1,
        z2: baseBuckets.z2,
        z3: baseBuckets.z3,
        z4: baseBuckets.z4,
        z5: baseBuckets.z5,
      };

  return {
    zoneSeconds,
    boundaries,
    usedPaceFallback,
  };
}
