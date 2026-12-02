import { SexForTrimp } from './types';

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

/**
 * rTSS (berbasis pace):
 * IF = NGP / v_T
 * rTSS = (t_moving / 36) * IF^2
 */
export function computeRtss(
  movingSec: number,
  ngpMps: number,
  thresholdVelocityMps: number,
): { intensityFactor: number; rtss: number } {
  if (movingSec <= 0 || ngpMps <= 0 || thresholdVelocityMps <= 0) {
    return { intensityFactor: 0, rtss: 0 };
  }

  const intensityFactor = ngpMps / thresholdVelocityMps;
  const rtss = (movingSec / 36) * intensityFactor * intensityFactor;
  return {
    intensityFactor: round2(intensityFactor),
    rtss: round2(rtss),
  };
}

export function getTrimpFactorK(sex: SexForTrimp = 'neutral'): number {
  if (sex === 'male') return 1.92;
  if (sex === 'female') return 1.67;
  return 1.8;
}

/**
 * Banister TRIMP & hrTSS:
 * TRIMP = sum((1/60) * dHRr * 0.64 * exp(k * dHRr))
 * Dinormalisasi ke skala 100 pada 1 jam tepat di LTHR.
 */
export function computeHrTssAndTrimp(
  hrStream: Array<number | null>,
  movingMask: boolean[],
  params: {
    restingHr: number;
    hrMax: number;
    lthr: number;
    sex?: SexForTrimp;
  },
): { trimp: number; hrTss: number } | null {
  const hrReserve = params.hrMax - params.restingHr;
  if (hrReserve <= 20) {
    return null;
  }

  const k = getTrimpFactorK(params.sex ?? 'neutral');
  let trimp = 0;
  let validMovingHrCount = 0;

  for (let i = 0; i < hrStream.length; i += 1) {
    if (!movingMask[i]) {
      continue;
    }
    const hr = hrStream[i];
    if (hr === null || hr <= 0) {
      continue;
    }
    validMovingHrCount += 1;
    const deltaHrr = Math.min(1.1, Math.max(0, (hr - params.restingHr) / hrReserve));
    trimp += (1 / 60) * deltaHrr * 0.64 * Math.exp(k * deltaHrr);
  }

  if (validMovingHrCount === 0) {
    return null;
  }

  const lthrRatio = Math.min(
    1,
    Math.max(0.4, (params.lthr - params.restingHr) / hrReserve),
  );
  const oneHourLthrTrimp =
    60 * lthrRatio * 0.64 * Math.exp(k * lthrRatio);

  if (oneHourLthrTrimp <= 0) {
    return null;
  }

  const hrTss = (trimp / oneHourLthrTrimp) * 100;
  return {
    trimp: round2(trimp),
    hrTss: round2(hrTss),
  };
}
