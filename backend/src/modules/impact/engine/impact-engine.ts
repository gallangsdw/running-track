import {
  ImpactAnalysisPayload,
  ImpactFactor,
  ZoneSecondsMap,
} from '../../../database/schema';
import { AppMode } from '../../metrics/engine/types';

export type PlannedSessionType =
  | 'easy'
  | 'threshold'
  | 'interval'
  | 'long'
  | 'strength'
  | 'rest'
  | 'race';

export interface PlannedSessionTarget {
  sessionType: PlannedSessionType;
  title?: string | null;
  targetDistanceM?: number | null;
  targetDurationSec?: number | null;
  targetLoad?: number | null;
}

export interface ImpactEvaluationInput {
  load: number;
  atlBefore: number;
  movingSec: number;
  distanceM: number;
  zoneSeconds: ZoneSecondsMap;
  hrDriftPct: number | null;
  driftStartKm?: number | null;
  recoveryHours: number;
  isEstimated: boolean;
  appMode: AppMode;
  matchStatus: 'unlinked' | 'linked' | 'extra';
  plannedSession?: PlannedSessionTarget | null;
}

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

function formatMinutes(sec: number): string {
  const mnt = Math.round(sec / 60);
  return `${mnt} mnt`;
}

function resolveTargetZones(sessionType: PlannedSessionType): {
  label: string;
  targetKeys: Array<keyof ZoneSecondsMap>;
  aboveKeys: Array<keyof ZoneSecondsMap>;
  expectedShare: number;
} {
  switch (sessionType) {
    case 'easy':
    case 'long':
      return {
        label: 'Z1–Z2 (Easy/Aerobik)',
        targetKeys: ['z1', 'z2'],
        aboveKeys: ['z4', 'z5'],
        expectedShare: 0.75,
      };
    case 'threshold':
      return {
        label: 'Z4 (Threshold)',
        targetKeys: ['z4'],
        aboveKeys: ['z5'],
        expectedShare: 0.35,
      };
    case 'interval':
      return {
        label: 'Z4–Z5 (Intensitas Tinggi)',
        targetKeys: ['z4', 'z5'],
        aboveKeys: [],
        expectedShare: 0.25,
      };
    case 'race':
      return {
        label: 'Z3–Z5 (Race Effort)',
        targetKeys: ['z3', 'z4', 'z5'],
        aboveKeys: [],
        expectedShare: 0.7,
      };
    case 'strength':
      return {
        label: 'Z1–Z3 (Strength / Neuromuscular)',
        targetKeys: ['z1', 'z2', 'z3'],
        aboveKeys: ['z5'],
        expectedShare: 0.7,
      };
    case 'rest':
    default:
      return {
        label: 'Istirahat',
        targetKeys: ['z1'],
        aboveKeys: ['z3', 'z4', 'z5'],
        expectedShare: 0,
      };
  }
}

function sumZones(
  zoneSeconds: ZoneSecondsMap,
  keys: Array<keyof ZoneSecondsMap>,
): number {
  return keys.reduce((acc, k) => acc + (zoneSeconds[k] ?? 0), 0);
}

export function determineImpactLevel(params: {
  load: number;
  atlBefore: number;
  highIntensityMin: number;
  movingSec: number;
  hrDriftPct: number | null;
  sessionType?: PlannedSessionType;
}): {
  level: ImpactAnalysisPayload['level'];
  levelLabel: string;
  loadRatio: number;
  baselineAtl: number;
} {
  const baselineAtl = Math.max(params.atlBefore, 25);
  const loadRatio = round2(params.load / baselineAtl);

  if (
    params.load >= 130 ||
    loadRatio > 1.6 ||
    (params.sessionType === 'race' && params.load >= 90) ||
    (params.movingSec >= 5400 && (params.hrDriftPct ?? 0) > 8)
  ) {
    return {
      level: 'sangat_berat',
      levelLabel: 'Dampak sangat berat',
      loadRatio,
      baselineAtl,
    };
  }

  if (
    params.load >= 85 ||
    loadRatio > 1.25 ||
    params.highIntensityMin > 25
  ) {
    return {
      level: 'berat',
      levelLabel: 'Dampak berat',
      loadRatio,
      baselineAtl,
    };
  }

  if (
    params.load >= 45 ||
    loadRatio >= 0.85 ||
    params.highIntensityMin >= 10
  ) {
    return {
      level: 'sedang',
      levelLabel: 'Dampak sedang',
      loadRatio,
      baselineAtl,
    };
  }

  return {
    level: 'ringan',
    levelLabel: 'Dampak ringan',
    loadRatio,
    baselineAtl,
  };
}

export function evaluateImpactAnalysis(
  input: ImpactEvaluationInput,
): ImpactAnalysisPayload {
  const highIntensitySec = input.zoneSeconds.z4 + input.zoneSeconds.z5;
  const highIntensityMin = round1(highIntensitySec / 60);

  const { level, levelLabel, loadRatio, baselineAtl } = determineImpactLevel({
    load: input.load,
    atlBefore: input.atlBefore,
    highIntensityMin,
    movingSec: input.movingSec,
    hrDriftPct: input.hrDriftPct,
    sessionType: input.plannedSession?.sessionType,
  });

  // Penentuan Verdict (TRD §4.2)
  let verdict: ImpactAnalysisPayload['verdict'] = 'extra';
  let verdictLabel = 'Tambahan';
  let targetZoneDetail: {
    label: string;
    actualSec: number;
    expectedMinSec: number;
    complianceRatio: number;
    aboveTargetSec: number;
  } | null = null;

  const isTrainingLinked =
    input.appMode === 'training' &&
    input.matchStatus === 'linked' &&
    Boolean(input.plannedSession) &&
    input.plannedSession!.sessionType !== 'rest';

  if (isTrainingLinked && input.plannedSession) {
    const planned = input.plannedSession;
    const zoneSpec = resolveTargetZones(planned.sessionType);
    const actualTargetSec = sumZones(input.zoneSeconds, zoneSpec.targetKeys);
    const aboveTargetSec = sumZones(input.zoneSeconds, zoneSpec.aboveKeys);
    const baseDur =
      planned.targetDurationSec && planned.targetDurationSec > 0
        ? planned.targetDurationSec
        : Math.max(1, input.movingSec);
    const expectedTargetSec = Math.max(60, baseDur * zoneSpec.expectedShare);
    const complianceRatio = actualTargetSec / expectedTargetSec;

    targetZoneDetail = {
      label: zoneSpec.label,
      actualSec: actualTargetSec,
      expectedMinSec: expectedTargetSec,
      complianceRatio,
      aboveTargetSec,
    };

    const aboveTargetRatio =
      input.movingSec > 0 ? aboveTargetSec / input.movingSec : 0;
    const loadRatioPlanned =
      planned.targetLoad && planned.targetLoad > 0
        ? input.load / planned.targetLoad
        : null;
    const distRatio =
      planned.targetDistanceM && planned.targetDistanceM > 0
        ? input.distanceM / planned.targetDistanceM
        : null;
    const durRatio =
      planned.targetDurationSec && planned.targetDurationSec > 0
        ? input.movingSec / planned.targetDurationSec
        : null;

    const isEasyDriftHigh =
      planned.sessionType === 'easy' &&
      input.hrDriftPct !== null &&
      input.hrDriftPct > 7;

    if (
      aboveTargetRatio > 0.2 ||
      (loadRatioPlanned !== null && loadRatioPlanned > 1.25) ||
      isEasyDriftHigh
    ) {
      verdict = 'harder';
      verdictLabel = 'Lebih keras dari target';
    } else if (
      (distRatio !== null && distRatio < 0.8) ||
      (durRatio !== null && durRatio < 0.8) ||
      complianceRatio < 0.75
    ) {
      verdict = 'below_target';
      verdictLabel = 'Di bawah target';
    } else {
      verdict = 'on_plan';
      verdictLabel = 'Sesuai rencana';
    }
  }

  // Bangun factors[] untuk bottom sheet "Kenapa?"
  const factors: ImpactFactor[] = [];

  if (targetZoneDetail) {
    const status: ImpactFactor['status'] =
      verdict === 'on_plan'
        ? 'pass'
        : verdict === 'harder'
          ? 'warn'
          : 'moderate';
    factors.push({
      metric: `Waktu di ${targetZoneDetail.label}`,
      actual: formatMinutes(targetZoneDetail.actualSec),
      threshold: `Target ≥ ${formatMinutes(targetZoneDetail.expectedMinSec)}`,
      status,
    });
  } else {
    factors.push({
      metric: 'Intensitas Tinggi (Z4+Z5)',
      actual: `${Math.round(highIntensityMin)} mnt`,
      threshold:
        highIntensityMin > 25
          ? 'Batas tinggi > 25 mnt'
          : highIntensityMin >= 10
            ? 'Zona sedang 10–25 mnt'
            : 'Rendah < 10 mnt',
      status:
        highIntensityMin > 25
          ? 'high'
          : highIntensityMin >= 10
            ? 'moderate'
            : 'good',
    });
  }

  factors.push({
    metric: 'Training Load',
    actual: `${Math.round(input.load)} rTSS`,
    threshold: `${loadRatio.toFixed(2)}× beban harian (ATL ${Math.round(baselineAtl)})`,
    status:
      loadRatio > 1.6
        ? 'high'
        : loadRatio > 1.25
          ? 'warn'
          : loadRatio >= 0.85
            ? 'moderate'
            : 'good',
  });

  if (input.hrDriftPct !== null) {
    const sign = input.hrDriftPct >= 0 ? '+' : '';
    factors.push({
      metric: 'HR Drift',
      actual: `${sign}${input.hrDriftPct.toFixed(1)}%`,
      threshold: 'Ambang stabil < 5%',
      status:
        input.hrDriftPct > 7
          ? 'warn'
          : input.hrDriftPct >= 5
            ? 'moderate'
            : 'good',
    });
  }

  if (input.plannedSession && isTrainingLinked && input.plannedSession.targetDistanceM) {
    const actualKm = round1(input.distanceM / 1000);
    const targetKm = round1(input.plannedSession.targetDistanceM / 1000);
    const ratio = input.distanceM / input.plannedSession.targetDistanceM;
    factors.push({
      metric: 'Jarak terhadap Rencana',
      actual: `${actualKm} km`,
      threshold: `Target ${targetKm} km (±15%)`,
      status: ratio >= 0.85 && ratio <= 1.15 ? 'pass' : 'moderate',
    });
  }

  if (input.isEstimated) {
    factors.push({
      metric: 'Sumber Intensitas',
      actual: 'Berbasis Pace (tanpa HR)',
      threshold: 'Estimasi beban otomatis',
      status: 'moderate',
    });
  }

  // Anotasi drift
  let driftAnnotation: ImpactAnalysisPayload['drift_annotation'];
  if (input.hrDriftPct !== null) {
    if (input.hrDriftPct >= 5) {
      const kmMark =
        input.driftStartKm !== null && input.driftStartKm !== undefined
          ? round1(input.driftStartKm)
          : round1((input.distanceM / 1000) * 0.55);
      driftAnnotation = {
        detected: true,
        km_mark: kmMark,
        note: `drift mulai km ${kmMark}`,
      };
    } else {
      driftAnnotation = {
        detected: false,
      };
    }
  }

  // Headline & Summary deterministik
  const { headline, summary } = buildHeadlineAndSummary({
    level,
    verdict,
    load: input.load,
    highIntensityMin,
    hrDriftPct: input.hrDriftPct,
    recoveryHours: input.recoveryHours,
    isEstimated: input.isEstimated,
    plannedSession: input.plannedSession,
    targetZoneDetail,
  });

  return {
    level,
    level_label: levelLabel,
    verdict,
    verdict_label: verdictLabel,
    headline,
    summary,
    recovery_hours: Math.round(input.recoveryHours),
    is_estimated: input.isEstimated,
    ...(driftAnnotation ? { drift_annotation: driftAnnotation } : {}),
    factors,
  };
}

function buildHeadlineAndSummary(params: {
  level: ImpactAnalysisPayload['level'];
  verdict: ImpactAnalysisPayload['verdict'];
  load: number;
  highIntensityMin: number;
  hrDriftPct: number | null;
  recoveryHours: number;
  isEstimated: boolean;
  plannedSession?: PlannedSessionTarget | null;
  targetZoneDetail: {
    label: string;
    actualSec: number;
    expectedMinSec: number;
  } | null;
}): { headline: string; summary: string } {
  const loadTxt = `${Math.round(params.load)} rTSS`;
  const recTxt = `estimasi pulih ±${Math.round(params.recoveryHours)} jam`;
  const driftTxt =
    params.hrDriftPct !== null
      ? `HR drift ${params.hrDriftPct >= 0 ? '+' : ''}${params.hrDriftPct.toFixed(1)}%${params.hrDriftPct < 5 ? ', stabil' : ', mulai meningkat'}.`
      : params.isEstimated
        ? 'Beban diperkirakan dari pace (tanpa sensor HR).'
        : 'Durasi singkat tanpa evaluasi HR drift.';

  if (params.verdict === 'on_plan' && params.targetZoneDetail) {
    return {
      headline: `${params.plannedSession?.title || 'Sesi latihan'} tercapai`,
      summary: `${formatMinutes(params.targetZoneDetail.actualSec)} di ${params.targetZoneDetail.label} (${loadTxt}). ${driftTxt}`,
    };
  }

  if (params.verdict === 'harder') {
    return {
      headline: 'Intensitas melebihi rencana',
      summary: `Beban tercatat ${loadTxt} dengan ${Math.round(params.highIntensityMin)} mnt di zona tinggi; ${recTxt}. ${driftTxt}`,
    };
  }

  if (params.verdict === 'below_target') {
    return {
      headline: 'Volume atau intensitas di bawah target',
      summary: `Tercatat ${loadTxt} (${recTxt}), lebih ringan dari target sesi rencana. ${driftTxt}`,
    };
  }

  // Verdict 'extra' (Free mode / unlinked / lari tambahan)
  switch (params.level) {
    case 'sangat_berat':
      return {
        headline: 'Sesi berintensitas sangat tinggi',
        summary: `Beban ${loadTxt} dengan ${Math.round(params.highIntensityMin)} mnt di Z4–Z5; ${recTxt}. ${driftTxt}`,
      };
    case 'berat':
      return {
        headline: 'Stimulus latihan berat tercatat',
        summary: `Beban ${loadTxt} memberi dorongan kebugaran signifikan (${recTxt}). ${driftTxt}`,
      };
    case 'sedang':
      return {
        headline: 'Lari aerobik moderat solid',
        summary: `Beban ${loadTxt} terjaga baik dengan ${recTxt}. ${driftTxt}`,
      };
    case 'ringan':
    default:
      return {
        headline: 'Lari pemulihan ringan',
        summary: `Beban ringan ${loadTxt} menjaga sirkulasi tanpa menambah kelelahan berarti (${recTxt}). ${driftTxt}`,
      };
  }
}
