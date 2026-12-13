import { getFormStatus } from './pmc';
import { medianNumber } from './recovery-readiness';
import { FormStatus, ReadinessStatus } from './types';

function clamp(v: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, v));
}

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

export interface RecoveryTileDetail {
  baseHours: number;
  hoursElapsed: number;
  latestActivityId: string | null;
  latestActivityTitle: string | null;
  latestLoad: number | null;
  z4PlusZ5Min: number | null;
  hrDriftPct: number | null;
  sleepModifierPct: -10 | 0 | 15;
  insight: string;
}

export interface ReadinessTileDetail {
  score: number | null;
  status: ReadinessStatus | null;
  tsb: number;
  tsbScore: number;
  sleepScore: number | null;
  rhrToday: number | null;
  rhrBaseline14d: number | null;
  rhrDelta: number | null;
  rhrScore: number | null;
  weightsUsed: {
    tsb: number;
    sleep: number;
    rhr: number;
  };
  redistributed: boolean;
  insight: string;
}

export interface TrainingLoadTileDetail {
  todayLoad: number;
  atl: number;
  ctl: number;
  tsb: number;
  loadRatio: number | null;
  formStatus: FormStatus;
  insight: string;
}

export interface SleepTileDetail {
  score: number | null;
  sleepSec: number | null;
  date: string | null;
  source: 'intervals_icu' | null;
  recoveryEffectLabel: string;
  insight: string;
}

export interface HomeTileDetails {
  recovery: RecoveryTileDetail;
  readiness: ReadinessTileDetail;
  trainingLoad: TrainingLoadTileDetail;
  sleep: SleepTileDetail;
}

export interface BuildHomeTileDetailsInput {
  recovery: {
    recoveryHours: number;
    latestActivityId: string | null;
    latestActivityTitle: string | null;
    latestLoad: number | null;
    z4PlusZ5Min: number | null;
    hrDriftPct: number | null;
    nextDaySleepScore: number | null;
    hoursElapsed: number | null;
  };
  readiness: {
    score: number | null;
    status: ReadinessStatus | null;
    tsb: number;
    sleepScore: number | null;
    rhrToday: number | null;
    rhr14DayHistory: number[];
  };
  trainingLoad: {
    todayLoad: number;
    atl: number;
    ctl: number;
    tsb: number;
  };
  sleep: {
    score: number | null;
    sleepSec: number | null;
    date: string | null;
  };
}

function buildRecoveryInsight(params: {
  latestActivityId: string | null;
  recoveryHours: number;
}): string {
  if (params.latestActivityId === null) {
    return 'Belum ada aktivitas lari tercatat. Mulai lari ringan untuk melihat estimasi waktu pulih.';
  }
  if (params.recoveryHours <= 0.5) {
    return 'Pemulihan penuh tercapai. Kamu siap menjalani sesi latihan berkualitas atau intensitas sesuai jadwal.';
  }
  const rounded = Math.round(params.recoveryHours);
  if (params.recoveryHours < 12) {
    return `Sisa pemulihan ringan (±${rounded} jam). Lari santai Z1–Z2 sudah aman dilakukan hari ini.`;
  }
  if (params.recoveryHours < 24) {
    return `Tubuh masih dalam fase pemulihan (±${rounded} jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif.`;
  }
  return `Beban lari terakhir masih terasa (±${rounded} jam). Disarankan istirahat atau lari sangat ringan Z1–Z2.`;
}

function buildReadinessInsight(params: {
  score: number | null;
  status: ReadinessStatus | null;
}): string {
  if (params.score === null || params.status === null) {
    return 'Data kesiapan belum tersedia. Hubungkan atau sinkronkan data latihan dan wellness terbaru.';
  }
  if (params.status === 'optimal') {
    return 'Kesiapan optimal. Tubuh berada dalam kondisi baik untuk sesi berkualitas seperti Threshold atau Long Run.';
  }
  if (params.status === 'cukup') {
    return 'Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini.';
  }
  return 'Kesiapan menurun. Prioritaskan istirahat, tidur cukup, atau lari pemulihan sangat ringan.';
}

function buildTrainingLoadInsight(params: {
  todayLoad: number;
  atl: number;
  loadRatio: number | null;
  formLabel: string;
}): string {
  const { todayLoad, atl, loadRatio, formLabel } = params;
  if (atl === 0 && todayLoad === 0) {
    return 'Belum ada beban latihan tercatat dalam 7 hari terakhir. Mulailah dengan volume ringan yang konsisten.';
  }
  const roundedToday = Math.round(todayLoad);
  const roundedAtl = Math.round(atl);
  if (todayLoad === 0) {
    return `Belum ada beban latihan hari ini. Rata-rata beban 7 hari (ATL) saat ini ${roundedAtl} dengan form ${formLabel}.`;
  }
  if (loadRatio === null || loadRatio > 1.3) {
    return `Beban hari ini (${roundedToday}) jauh di atas rata-rata 7 hari (ATL ${roundedAtl}). Pastikan pemulihan cukup sebelum sesi berat berikutnya.`;
  }
  if (loadRatio >= 0.8) {
    return `Beban hari ini (${roundedToday}) seimbang dengan rata-rata 7 hari (ATL ${roundedAtl}), menjaga ritme latihan tetap stabil.`;
  }
  return `Beban hari ini (${roundedToday}) lebih ringan dari rata-rata 7 hari (ATL ${roundedAtl}), membantu menurunkan kelelahan.`;
}

function buildSleepEffectAndInsight(score: number | null): {
  recoveryEffectLabel: string;
  insight: string;
} {
  if (score === null) {
    return {
      recoveryEffectLabel: 'Belum tersedia',
      insight:
        'Data tidur terbaru belum masuk dari Huawei Health ke Intervals.icu. Pastikan sinkronisasi pagi sudah berjalan.',
    };
  }
  if (score >= 80) {
    return {
      recoveryEffectLabel: 'Mempercepat pulih (-10%)',
      insight: `Kualitas tidur sangat baik (${score}). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan.`,
    };
  }
  if (score >= 60) {
    return {
      recoveryEffectLabel: 'Netral (0%)',
      insight: `Kualitas tidur cukup (${score}). Tidak menambah beban pemulihan, namun jaga konsistensi durasi tidur malam ini.`,
    };
  }
  return {
    recoveryEffectLabel: 'Memperlambat pulih (+15%)',
    insight: `Kualitas tidur kurang optimal (${score}). Menambah estimasi waktu pulih (+15%) — pertimbangkan intensitas lebih ringan hari ini.`,
  };
}

function resolveNormalizedWeights(params: {
  hasSleep: boolean;
  hasRhr: boolean;
}): {
  weightsUsed: { tsb: number; sleep: number; rhr: number };
  redistributed: boolean;
} {
  if (params.hasSleep && params.hasRhr) {
    return {
      weightsUsed: { tsb: 40, sleep: 30, rhr: 30 },
      redistributed: false,
    };
  }
  if (params.hasSleep && !params.hasRhr) {
    return {
      weightsUsed: { tsb: 57, sleep: 43, rhr: 0 },
      redistributed: true,
    };
  }
  if (!params.hasSleep && params.hasRhr) {
    return {
      weightsUsed: { tsb: 57, sleep: 0, rhr: 43 },
      redistributed: true,
    };
  }
  return {
    weightsUsed: { tsb: 100, sleep: 0, rhr: 0 },
    redistributed: true,
  };
}

export function buildHomeTileDetails(
  input: BuildHomeTileDetailsInput,
): HomeTileDetails {
  const { recovery: recIn, readiness: rdyIn, trainingLoad: tlIn, sleep: slpIn } =
    input;

  // 1. Recovery detail
  const hasLatestActivity = recIn.latestActivityId !== null;
  const baseHours = hasLatestActivity
    ? round1(
        Math.min(
          72,
          Math.max(
            0,
            6 +
              0.35 * Math.max(0, recIn.latestLoad ?? 0) +
              0.25 * Math.max(0, recIn.z4PlusZ5Min ?? 0) +
              Math.max(0, ((recIn.hrDriftPct ?? 0) - 5) * 1.5),
          ),
        ),
      )
    : 0;
  const hoursElapsed = hasLatestActivity
    ? round1(Math.max(0, recIn.hoursElapsed ?? 0))
    : 0;

  let sleepModifierPct: -10 | 0 | 15 = 0;
  if (
    recIn.nextDaySleepScore !== null &&
    recIn.nextDaySleepScore !== undefined
  ) {
    if (recIn.nextDaySleepScore >= 80) {
      sleepModifierPct = -10;
    } else if (recIn.nextDaySleepScore < 60) {
      sleepModifierPct = 15;
    }
  }

  const recovery: RecoveryTileDetail = {
    baseHours,
    hoursElapsed,
    latestActivityId: recIn.latestActivityId,
    latestActivityTitle: recIn.latestActivityTitle,
    latestLoad: recIn.latestLoad !== null ? round1(recIn.latestLoad) : null,
    z4PlusZ5Min:
      recIn.z4PlusZ5Min !== null ? round1(recIn.z4PlusZ5Min) : null,
    hrDriftPct: recIn.hrDriftPct !== null ? round1(recIn.hrDriftPct) : null,
    sleepModifierPct,
    insight: buildRecoveryInsight({
      latestActivityId: recIn.latestActivityId,
      recoveryHours: recIn.recoveryHours,
    }),
  };

  // 2. Readiness detail
  const tsbScore = round1(clamp(50 + rdyIn.tsb * 1.6, 0, 100));
  const validHistory = rdyIn.rhr14DayHistory.filter(
    (v) => Number.isFinite(v) && v > 0,
  );
  const rawBaseline =
    validHistory.length > 0
      ? medianNumber(validHistory)
      : rdyIn.rhrToday !== null
        ? rdyIn.rhrToday
        : null;
  const rhrBaseline14d = rawBaseline !== null ? round1(rawBaseline) : null;
  const rhrDelta =
    rdyIn.rhrToday !== null && rhrBaseline14d !== null
      ? round1(rdyIn.rhrToday - rhrBaseline14d)
      : null;
  const rhrScore =
    rhrDelta !== null ? round1(clamp(85 - rhrDelta * 6, 0, 100)) : null;

  const { weightsUsed, redistributed } = resolveNormalizedWeights({
    hasSleep: rdyIn.sleepScore !== null && rdyIn.sleepScore !== undefined,
    hasRhr: rdyIn.rhrToday !== null && rdyIn.rhrToday !== undefined,
  });

  const readiness: ReadinessTileDetail = {
    score: rdyIn.score,
    status: rdyIn.status,
    tsb: round1(rdyIn.tsb),
    tsbScore,
    sleepScore: rdyIn.sleepScore,
    rhrToday: rdyIn.rhrToday,
    rhrBaseline14d,
    rhrDelta,
    rhrScore,
    weightsUsed,
    redistributed,
    insight: buildReadinessInsight({
      score: rdyIn.score,
      status: rdyIn.status,
    }),
  };

  // 3. Training Load detail
  const loadRatio =
    tlIn.atl > 0 ? round2(tlIn.todayLoad / tlIn.atl) : null;
  const form = getFormStatus(tlIn.tsb);

  const trainingLoad: TrainingLoadTileDetail = {
    todayLoad: round1(tlIn.todayLoad),
    atl: round1(tlIn.atl),
    ctl: round1(tlIn.ctl),
    tsb: round1(tlIn.tsb),
    loadRatio,
    formStatus: form.status,
    insight: buildTrainingLoadInsight({
      todayLoad: tlIn.todayLoad,
      atl: tlIn.atl,
      loadRatio,
      formLabel: form.label,
    }),
  };

  // 4. Sleep detail
  const sleepMeta = buildSleepEffectAndInsight(slpIn.score);
  const sleep: SleepTileDetail = {
    score: slpIn.score,
    sleepSec: slpIn.sleepSec,
    date: slpIn.date,
    source: slpIn.score !== null ? 'intervals_icu' : null,
    recoveryEffectLabel: sleepMeta.recoveryEffectLabel,
    insight: sleepMeta.insight,
  };

  return {
    recovery,
    readiness,
    trainingLoad,
    sleep,
  };
}
