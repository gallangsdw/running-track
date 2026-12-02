import {
  DEFAULT_HR_MAX,
  DEFAULT_LTHR,
  DEFAULT_THRESHOLD_PACE_SEC,
  calculateVdotFromRace,
  velocityAtVdotIntensityMps,
} from '../../metrics/engine/zones';
import {
  BlockPhase,
  GenerateTrainingBlockInput,
  GeneratedPlannedSession,
  GeneratedTrainingBlock,
  PlanSessionSegment,
  SessionType,
  TrainingMethodology,
  WeeklyVolumeSummary,
} from './types';

const MS_PER_DAY = 86_400_000;
const QUALITY_TYPES = new Set<SessionType>([
  'threshold',
  'interval',
  'long',
  'race',
]);

export function isQualitySessionType(type: SessionType): boolean {
  return QUALITY_TYPES.has(type);
}

export function parseUtcDate(dateStr: string): Date {
  return new Date(`${dateStr}T00:00:00Z`);
}

export function formatUtcDate(date: Date): string {
  return date.toISOString().slice(0, 10);
}

export function addDaysUtc(dateStr: string, days: number): string {
  const ms = parseUtcDate(dateStr).getTime() + days * MS_PER_DAY;
  return formatUtcDate(new Date(ms));
}

export function diffDaysUtc(fromStr: string, toStr: string): number {
  return Math.round(
    (parseUtcDate(toStr).getTime() - parseUtcDate(fromStr).getTime()) /
      MS_PER_DAY,
  );
}

function getDayOfWeekUtc(dateStr: string): number {
  return parseUtcDate(dateStr).getUTCDay(); // 0=Sun..6=Sat
}

interface DanielsPaces {
  easyMin: number;
  easyMax: number;
  marathon: number;
  threshold: number;
  interval: number;
  repetition: number;
}

function resolveVdotAndPaces(input: GenerateTrainingBlockInput): {
  vdot: number;
  paces: DanielsPaces;
} {
  let vdot = input.vdot ?? null;
  if (
    vdot === null &&
    input.targetTimeSec &&
    input.targetTimeSec > 0 &&
    input.eventDistanceM > 0
  ) {
    vdot = calculateVdotFromRace(input.eventDistanceM, input.targetTimeSec);
  }
  if (vdot === null) {
    const tPace = input.thresholdPaceSec ?? DEFAULT_THRESHOLD_PACE_SEC;
    // Estimasi VDOT dari 10K equivalent (threshold ~88% VO2max, ~1 jam)
    const approx10kTimeSec = Math.round(tPace * 10 * 0.98);
    vdot = calculateVdotFromRace(10_000, approx10kTimeSec);
  }

  const toPaceSec = (pctVo2: number): number =>
    Math.round(1000 / velocityAtVdotIntensityMps(vdot!, pctVo2));

  return {
    vdot,
    paces: {
      easyMin: toPaceSec(0.72),
      easyMax: toPaceSec(0.62),
      marathon: toPaceSec(0.8),
      threshold: input.thresholdPaceSec ?? toPaceSec(0.88),
      interval: toPaceSec(0.98),
      repetition: toPaceSec(1.05),
    },
  };
}

function computePhaseSchedule(totalWeeks: number): BlockPhase[] {
  if (totalWeeks <= 1) {
    return ['taper'];
  }
  if (totalWeeks === 2) {
    return ['build', 'taper'];
  }
  if (totalWeeks === 3) {
    return ['base', 'build', 'taper'];
  }

  const taperWeeks = totalWeeks >= 8 ? 2 : 1;
  const remaining = totalWeeks - taperWeeks;
  const baseWeeks = Math.max(1, Math.round(remaining * (0.3 / 0.85)));
  const peakWeeks = Math.max(1, Math.round(remaining * (0.2 / 0.85)));
  const buildWeeks = Math.max(1, remaining - baseWeeks - peakWeeks);

  const phases: BlockPhase[] = [];
  for (let i = 0; i < baseWeeks; i++) phases.push('base');
  for (let i = 0; i < buildWeeks; i++) phases.push('build');
  for (let i = 0; i < peakWeeks; i++) phases.push('peak');
  for (let i = 0; i < taperWeeks; i++) phases.push('taper');

  while (phases.length > totalWeeks) {
    const idx = phases.indexOf('build');
    if (idx !== -1) phases.splice(idx, 1);
    else phases.shift();
  }
  while (phases.length < totalWeeks) {
    phases.unshift('base');
  }
  return phases;
}

function getMethodologyQualityTypes(
  methodology: TrainingMethodology,
  phase: BlockPhase,
  trainingDays: number,
): SessionType[] {
  if (phase === 'taper') {
    return ['threshold'];
  }
  switch (methodology) {
    case 'base':
      return ['long'];
    case 'norwegian':
      if (trainingDays >= 5 && phase !== 'base') {
        return ['threshold', 'threshold', 'long'];
      }
      return ['threshold', 'long'];
    case 'polarized':
      return ['interval', 'long'];
    case 'pyramidal':
      return phase === 'peak'
        ? ['threshold', 'interval', 'long']
        : ['threshold', 'long'];
    case 'daniels':
      if (phase === 'base') return ['interval', 'long'];
      if (phase === 'build') return ['interval', 'threshold', 'long'];
      return ['threshold', 'long'];
    case 'threshold':
    default:
      if (phase === 'peak' && trainingDays >= 5) {
        return ['threshold', 'interval', 'long'];
      }
      return ['threshold', 'long'];
  }
}

/**
 * Memilih slot hari latihan dalam 1 minggu (0..6 relatif terhadap startDate minggu)
 * dengan memastikan tidak ada 2 sesi quality berurutan dan long run di hari pilihan user.
 */
function assignWeekSessionTypes(
  weekDates: string[],
  trainingDays: number,
  longRunDayOfWeek: number,
  qualityQueue: SessionType[],
  previousDayWasQuality: boolean,
  eventDate: string,
): Array<{ date: string; type: SessionType }> {
  const n = weekDates.length; // biasanya 7, bisa < 7 di minggu terakhir
  const activeIndices = new Set<number>();

  const longIdx = weekDates.findIndex(
    (d) => getDayOfWeekUtc(d) === longRunDayOfWeek && d !== eventDate,
  );
  const eventIdx = weekDates.findIndex((d) => d === eventDate);

  if (eventIdx !== -1) {
    activeIndices.add(eventIdx);
  }
  if (longIdx !== -1 && longIdx !== eventIdx) {
    activeIndices.add(longIdx);
  }

  // Isi sisa hari latihan secara merata
  const targetCount = Math.min(trainingDays, n);
  const step = n / Math.max(1, targetCount);
  for (let k = 0; k < targetCount && activeIndices.size < targetCount; k++) {
    const candidate = Math.min(n - 1, Math.round(k * step));
    if (!activeIndices.has(candidate)) {
      activeIndices.add(candidate);
    }
  }
  for (let i = 0; i < n && activeIndices.size < targetCount; i++) {
    if (!activeIndices.has(i)) {
      activeIndices.add(i);
    }
  }

  const result: Array<{ date: string; type: SessionType }> = weekDates.map(
    (date, idx) => ({
      date,
      type: activeIndices.has(idx) ? 'easy' : 'rest',
    }),
  );

  // Tempatkan race pada eventDate
  if (eventIdx !== -1) {
    result[eventIdx].type = 'race';
    // Hari sebelum race wajib rest/easy ringan (tidak quality)
    if (eventIdx > 0 && result[eventIdx - 1].type !== 'rest') {
      result[eventIdx - 1].type = 'easy';
    }
  }

  const dayBeforeEventDate = addDaysUtc(eventDate, -1);

  const canPlaceQualityAt = (idx: number): boolean => {
    if (result[idx].type === 'rest' || result[idx].type === 'race') {
      return false;
    }
    if (weekDates[idx] === dayBeforeEventDate) {
      return false;
    }
    if (idx === 0 && previousDayWasQuality) {
      return false;
    }
    if (idx > 0 && isQualitySessionType(result[idx - 1].type)) {
      return false;
    }
    if (idx + 1 < n && isQualitySessionType(result[idx + 1].type)) {
      return false;
    }
    return true;
  };

  // Tempatkan long run dulu jika diminta di minggu ini
  const remainingQuality = [...qualityQueue];
  const longQueueIdx = remainingQuality.indexOf('long');
  if (longQueueIdx !== -1 && longIdx !== -1 && canPlaceQualityAt(longIdx)) {
    result[longIdx].type = 'long';
    remainingQuality.splice(longQueueIdx, 1);
  }

  // Tempatkan sisa quality sessions pada slot yang aman dari back-to-back
  for (const qType of remainingQuality) {
    if (qType === 'long' && eventIdx !== -1) {
      continue; // Minggu race tidak perlu long run terpisah
    }
    let placed = false;
    for (let i = 0; i < n; i++) {
      if (result[i].type === 'easy' && canPlaceQualityAt(i)) {
        result[i].type = qType;
        placed = true;
        break;
      }
    }
    if (!placed) {
      // Abaikan daripada melanggar hard constraint no back-to-back quality
    }
  }

  return result;
}

function buildSessionDetails(
  sessionType: SessionType,
  phase: BlockPhase,
  methodology: TrainingMethodology,
  distanceM: number,
  paces: DanielsPaces,
  lthr: number,
  hrMax: number,
  eventName: string,
): Omit<GeneratedPlannedSession, 'scheduledDate' | 'phase' | 'sessionType'> {
  const estimateDuration = (distM: number, paceSec: number): number =>
    Math.max(600, Math.round((distM / 1000) * paceSec));

  const estimateLoad = (durSec: number, factor: number): number =>
    Math.round((durSec / 3600) * factor * 100) / 100;

  if (sessionType === 'rest') {
    return {
      title: 'Istirahat / Pemulihan',
      targetDistanceM: null,
      targetDurationSec: null,
      targetPaceMinSec: null,
      targetPaceMaxSec: null,
      targetHrMin: null,
      targetHrMax: null,
      targetLoad: 0,
      segments: [{ label: 'Full rest atau mobilitas ringan' }],
      notes: 'Fokus tidur cukup dan hidrasi.',
    };
  }

  if (sessionType === 'race') {
    const durSec = estimateDuration(distanceM, paces.marathon);
    return {
      title: `Race Day: ${eventName}`,
      targetDistanceM: Math.round(distanceM),
      targetDurationSec: durSec,
      targetPaceMinSec: paces.threshold,
      targetPaceMaxSec: paces.marathon,
      targetHrMin: Math.round(lthr * 0.92),
      targetHrMax: Math.round(hrMax * 0.97),
      targetLoad: estimateLoad(durSec, 1.05),
      segments: [
        {
          label: `Target Race ${(distanceM / 1000).toFixed(1)} km`,
          distanceM: Math.round(distanceM),
          zone: 'Z3-Z4',
        },
      ],
      notes: 'Mulai terkontrol di 20% awal, pertahankan ritme hingga garis finis.',
    };
  }

  if (sessionType === 'threshold') {
    const durSec = estimateDuration(distanceM, paces.threshold + 20);
    const warmupSec = 600;
    const cooldownSec = 600;
    const workSec = Math.max(600, durSec - warmupSec - cooldownSec);
    const repCount = methodology === 'norwegian' ? 4 : 3;
    const repSec = Math.round(workSec / repCount);
    const segments: PlanSessionSegment[] = [
      {
        label: 'Pemanasan Easy',
        durationSec: warmupSec,
        targetPaceMinSec: paces.easyMin,
        targetPaceMaxSec: paces.easyMax,
        zone: 'Z1-Z2',
      },
      {
        label: `${repCount}×${Math.round(repSec / 60)}' Threshold (istirahat 90" jog)`,
        durationSec: workSec,
        targetPaceMinSec: paces.threshold - 5,
        targetPaceMaxSec: paces.threshold + 5,
        zone: 'Z4',
      },
      {
        label: 'Pendinginan Easy',
        durationSec: cooldownSec,
        targetPaceMinSec: paces.easyMin,
        targetPaceMaxSec: paces.easyMax,
        zone: 'Z1-Z2',
      },
    ];
    return {
      title:
        methodology === 'norwegian'
          ? 'Norwegian Cruise Threshold'
          : 'Threshold Cruise Intervals',
      targetDistanceM: Math.round(distanceM),
      targetDurationSec: durSec,
      targetPaceMinSec: paces.threshold - 5,
      targetPaceMaxSec: paces.threshold + 8,
      targetHrMin: Math.round(lthr * 0.95),
      targetHrMax: Math.round(lthr * 1.02),
      targetLoad: estimateLoad(durSec, 0.95),
      segments,
      notes: 'Jaga usaha tetap terkontrol di zona Z4 tanpa sprint di akhir.',
    };
  }

  if (sessionType === 'interval') {
    const durSec = estimateDuration(distanceM, paces.interval + 35);
    const segments: PlanSessionSegment[] = [
      {
        label: 'Pemanasan Easy + Strides',
        durationSec: 720,
        targetPaceMinSec: paces.easyMin,
        targetPaceMaxSec: paces.easyMax,
        zone: 'Z1-Z2',
      },
      {
        label: '5×3\' VO2max Interval (istirahat 2\' jog)',
        durationSec: 900,
        targetPaceMinSec: paces.interval - 5,
        targetPaceMaxSec: paces.interval + 5,
        zone: 'Z5',
      },
      {
        label: 'Pendinginan Easy',
        durationSec: Math.max(480, durSec - 1620),
        targetPaceMinSec: paces.easyMin,
        targetPaceMaxSec: paces.easyMax,
        zone: 'Z1-Z2',
      },
    ];
    return {
      title: 'VO2max Intervals',
      targetDistanceM: Math.round(distanceM),
      targetDurationSec: durSec,
      targetPaceMinSec: paces.interval - 5,
      targetPaceMaxSec: paces.interval + 8,
      targetHrMin: Math.round(lthr * 1.0),
      targetHrMax: Math.round(hrMax * 0.96),
      targetLoad: estimateLoad(durSec, 1.0),
      segments,
      notes: 'Fokus mekanik lari rileks dan pemulihan penuh antar repetisi.',
    };
  }

  if (sessionType === 'long') {
    const durSec = estimateDuration(distanceM, paces.easyMin + 5);
    return {
      title:
        phase === 'peak' ? 'Long Run (Progressive Finish)' : 'Long Aerobic Run',
      targetDistanceM: Math.round(distanceM),
      targetDurationSec: durSec,
      targetPaceMinSec: paces.easyMin,
      targetPaceMaxSec: paces.easyMax,
      targetHrMin: Math.round(lthr * 0.78),
      targetHrMax: Math.round(lthr * 0.89),
      targetLoad: estimateLoad(durSec, 0.72),
      segments: [
        {
          label: `Lari Jauh Aerobik ${(distanceM / 1000).toFixed(1)} km`,
          distanceM: Math.round(distanceM),
          targetPaceMinSec: paces.easyMin,
          targetPaceMaxSec: paces.easyMax,
          zone: 'Z2',
        },
      ],
      notes: 'Pertahankan hidrasi dan pace santai di zona aerobik.',
    };
  }

  // Easy / Recovery
  const isRecoveryPhase = phase === 'recovery';
  const durSec = estimateDuration(distanceM, paces.easyMin + 10);
  const hasStrides = !isRecoveryPhase && methodology === 'base';
  return {
    title: isRecoveryPhase
      ? 'Recovery Shakeout Run'
      : hasStrides
        ? 'Easy Run + 4×20" Strides'
        : 'Easy Aerobic Run',
    targetDistanceM: Math.round(distanceM),
    targetDurationSec: durSec,
    targetPaceMinSec: paces.easyMin,
    targetPaceMaxSec: paces.easyMax + 15,
    targetHrMin: Math.round(lthr * 0.72),
    targetHrMax: Math.round(lthr * 0.85),
    targetLoad: estimateLoad(durSec, 0.62),
    segments: [
      {
        label: isRecoveryPhase
          ? 'Lari Pemulihan Santai'
          : 'Lari Mudah Konversasional',
        distanceM: Math.round(distanceM),
        targetPaceMinSec: paces.easyMin,
        targetPaceMaxSec: paces.easyMax + 15,
        zone: 'Z1-Z2',
      },
    ],
    notes: isRecoveryPhase
      ? 'Intensitas dibatasi Z1–Z2 untuk pemulihan pasca-race.'
      : 'Harus terasa ringan dan mampu berbicara dalam kalimat penuh.',
  };
}

export function generateTrainingBlock(
  input: GenerateTrainingBlockInput,
): GeneratedTrainingBlock {
  const totalDays = Math.max(7, diffDaysUtc(input.startDate, input.eventDate) + 1);
  const totalWeeks = Math.max(1, Math.ceil(totalDays / 7));
  const trainingDays = Math.min(7, Math.max(3, Math.round(input.trainingDaysPerWeek)));
  const initialKm = Math.max(10, input.initialWeeklyVolumeKm);

  // Norwegian Safety Guard (TRD §5.1)
  const riskWarnings: string[] = [];
  let requiresRiskConfirmation = false;
  if (input.methodology === 'norwegian') {
    if (input.initialWeeklyVolumeKm < 50) {
      requiresRiskConfirmation = true;
      riskWarnings.push(
        `Volume mingguan awal (${input.initialWeeklyVolumeKm.toFixed(1)} km) berada di bawah ambang aman 50 km/minggu untuk metodologi Norwegian.`,
      );
    }
    if (input.currentCtl < 40) {
      requiresRiskConfirmation = true;
      riskWarnings.push(
        `Fitness saat ini (CTL ${input.currentCtl.toFixed(1)}) berada di bawah ambang aman 40 untuk beban double-threshold Norwegian.`,
      );
    }
  }

  const { vdot, paces } = resolveVdotAndPaces(input);
  const lthr = input.lthr ?? DEFAULT_LTHR;
  const hrMax = input.hrMax ?? DEFAULT_HR_MAX;
  const weekPhases = computePhaseSchedule(totalWeeks);

  const sessions: GeneratedPlannedSession[] = [];
  const weeklySummary: WeeklyVolumeSummary[] = [];

  let prevBuildVolumeKm = initialKm;
  let prevWeekWasQualityEnd = false;

  for (let w = 0; w < totalWeeks; w++) {
    const weekStart = addDaysUtc(input.startDate, w * 7);
    const weekDates: string[] = [];
    for (let d = 0; d < 7; d++) {
      const dateStr = addDaysUtc(weekStart, d);
      if (dateStr <= input.eventDate) {
        weekDates.push(dateStr);
      }
    }
    if (weekDates.length === 0) break;

    const phase = weekPhases[w];
    const isLastWeek = w === totalWeeks - 1;
    // Sisipkan deload setiap minggu ke-4 (indeks 3, 7, 11...) bila bukan taper/race week
    const isDeload = !isLastWeek && phase !== 'taper' && (w + 1) % 4 === 0;

    let targetWeekKm: number;
    if (w === 0) {
      targetWeekKm = initialKm;
    } else if (phase === 'taper') {
      targetWeekKm = isLastWeek
        ? prevBuildVolumeKm * 0.55
        : prevBuildVolumeKm * 0.72;
    } else if (isDeload) {
      // Penurunan 22% (dalam rentang 20-25%)
      targetWeekKm = prevBuildVolumeKm * 0.78;
    } else {
      const growthFactor = phase === 'base' ? 1.07 : phase === 'build' ? 1.09 : 1.05;
      // Hard constraint: maks +10% dari minggu non-deload sebelumnya
      targetWeekKm = Math.min(
        prevBuildVolumeKm * 1.1,
        prevBuildVolumeKm * growthFactor,
      );
      prevBuildVolumeKm = targetWeekKm;
    }

    targetWeekKm = Math.round(targetWeekKm * 10) / 10;

    const qualityQueue = isDeload
      ? (['long'] as SessionType[])
      : getMethodologyQualityTypes(input.methodology, phase, trainingDays);

    const assigned = assignWeekSessionTypes(
      weekDates,
      trainingDays,
      input.longRunDayOfWeek,
      qualityQueue,
      prevWeekWasQualityEnd,
      input.eventDate,
    );

    const activeRunSlots = assigned.filter((a) => a.type !== 'rest');
    const weekDistanceM = targetWeekKm * 1000;

    // Alokasikan jarak proporsional per tipe sesi
    const weights = activeRunSlots.map((slot) => {
      if (slot.type === 'race') return 0;
      if (slot.type === 'long') return 1.65;
      if (slot.type === 'threshold' || slot.type === 'interval') return 1.15;
      return 0.85;
    });
    const totalWeight = weights.reduce<number>((s, v) => s + v, 0);
    const hasRace = activeRunSlots.some((s) => s.type === 'race');
    const nonRaceBudgetM = hasRace
      ? Math.max(0, weekDistanceM - input.eventDistanceM)
      : weekDistanceM;

    let runIdx = 0;
    for (const slot of assigned) {
      let sessionDistM = 0;
      if (slot.type === 'race') {
        sessionDistM = input.eventDistanceM;
      } else if (slot.type !== 'rest') {
        const wVal = weights[runIdx] ?? 1;
        sessionDistM =
          totalWeight > 0 ? (nonRaceBudgetM * wVal) / totalWeight : 5000;
        sessionDistM = Math.max(3000, Math.round(sessionDistM / 100) * 100);
      }
      if (slot.type !== 'rest') {
        runIdx++;
      }

      const details = buildSessionDetails(
        slot.type,
        phase,
        input.methodology,
        sessionDistM,
        paces,
        lthr,
        hrMax,
        input.eventName,
      );

      sessions.push({
        scheduledDate: slot.date,
        phase,
        sessionType: slot.type,
        ...details,
      });
    }

    const lastSlot = assigned[assigned.length - 1];
    prevWeekWasQualityEnd = lastSlot ? isQualitySessionType(lastSlot.type) : false;

    weeklySummary.push({
      weekIndex: w + 1,
      startDate: weekStart,
      phase,
      isDeload,
      plannedDistanceKm: targetWeekKm,
      sessionCount: activeRunSlots.length,
    });
  }

  // Tambahkan fase Recovery 7 hari pasca-race (TRD §5.1)
  const recoveryEndDate = addDaysUtc(input.eventDate, 7);
  for (let d = 1; d <= 7; d++) {
    const recDate = addDaysUtc(input.eventDate, d);
    const isRunDay = d === 3 || d === 5 || d === 7;
    const sessionType: SessionType = isRunDay ? 'easy' : 'rest';
    const distM = isRunDay ? (d === 7 ? 6000 : 4000) : 0;
    const details = buildSessionDetails(
      sessionType,
      'recovery',
      input.methodology,
      distM,
      paces,
      lthr,
      hrMax,
      input.eventName,
    );
    sessions.push({
      scheduledDate: recDate,
      phase: 'recovery',
      sessionType,
      ...details,
    });
  }

  // Ringkas fase unik
  const phaseCounts = new Map<BlockPhase, number>();
  for (const p of weekPhases) {
    phaseCounts.set(p, (phaseCounts.get(p) ?? 0) + 1);
  }
  const phases: Array<{ phase: BlockPhase; weeks: number }> = (
    ['base', 'build', 'peak', 'taper'] as BlockPhase[]
  )
    .filter((p) => (phaseCounts.get(p) ?? 0) > 0)
    .map((p) => ({ phase: p, weeks: phaseCounts.get(p)! }));
  phases.push({ phase: 'recovery', weeks: 1 });

  return {
    methodology: input.methodology,
    requiresRiskConfirmation,
    riskWarnings,
    vdotUsed: vdot,
    phases,
    weeklySummary,
    sessions,
    recoveryEndDate,
  };
}
