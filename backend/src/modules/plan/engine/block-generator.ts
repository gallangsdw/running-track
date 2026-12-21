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
  fitnessGapWarning: string | null;
} {
  const hasTargetTime = Boolean(
    input.targetTimeSec && input.targetTimeSec > 0 && input.eventDistanceM > 0,
  );

  const profileVdot =
    input.vdot !== null && input.vdot !== undefined
      ? input.vdot
      : input.thresholdPaceSec && input.thresholdPaceSec > 0
        ? calculateVdotFromRace(
            10_000,
            Math.round(input.thresholdPaceSec * 10 * 0.98),
          )
        : null;

  let vdot: number;
  let fitnessGapWarning: string | null = null;

  if (hasTargetTime) {
    vdot = calculateVdotFromRace(input.eventDistanceM, input.targetTimeSec!);
    if (profileVdot !== null && vdot - profileVdot > 3) {
      fitnessGapWarning = `Target race (VDOT ${vdot.toFixed(1)}) cukup ambisius dibanding estimasi fitness profil saat ini (VDOT ${profileVdot.toFixed(1)}). Pace latihan disesuaikan ke target race; pantau rasa lelah dan sesuaikan jika terlalu berat.`;
    }
  } else if (profileVdot !== null) {
    vdot = profileVdot;
  } else {
    const approx10kTimeSec = Math.round(DEFAULT_THRESHOLD_PACE_SEC * 10 * 0.98);
    vdot = calculateVdotFromRace(10_000, approx10kTimeSec);
  }

  const toPaceSec = (pctVo2: number): number =>
    Math.round(1000 / velocityAtVdotIntensityMps(vdot, pctVo2));

  return {
    vdot,
    fitnessGapWarning,
    paces: {
      easyMin: toPaceSec(0.72),
      easyMax: toPaceSec(0.62),
      marathon: toPaceSec(0.8),
      threshold: hasTargetTime
        ? toPaceSec(0.88)
        : (input.thresholdPaceSec ?? toPaceSec(0.88)),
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

export type StrengthTemplateVariant = 'A' | 'B' | 'C' | 'D';

export function buildStrengthSessionTemplate(
  variant: StrengthTemplateVariant,
  lthr: number,
): Omit<GeneratedPlannedSession, 'scheduledDate' | 'phase' | 'sessionType'> {
  const targetHrMin = Math.round(lthr * 0.6);
  const targetHrMax = Math.round(lthr * 0.8);
  const estimateLoad = (durSec: number, factor: number): number =>
    Math.round((durSec / 3600) * factor * 100) / 100;

  const warmupSegment: PlanSessionSegment = {
    label: "Pemanasan Mobilitas 5'",
    durationSec: 300,
    zone: 'Z1',
    category: 'warmup',
    equipment: 'bodyweight',
    description:
      'Leg swing depan-samping, hip circle, dan ankle mobility untuk menyiapkan sendi pinggul, lutut, serta pergelangan kaki.',
  };

  const cooldownSegment: PlanSessionSegment = {
    label: "Pendinginan 5'",
    durationSec: 300,
    zone: 'Z1',
    category: 'cooldown',
    equipment: 'bodyweight',
    description:
      'Peregangan statis ringan hamstring, betis, hip flexor, dan bahu sambil menurunkan detak jantung perlahan.',
  };

  if (variant === 'A') {
    const durSec = 2400;
    return {
      title: 'Strength A — Lower Body & Upper Push',
      targetDistanceM: null,
      targetDurationSec: durSec,
      targetPaceMinSec: null,
      targetPaceMaxSec: null,
      targetHrMin,
      targetHrMax,
      targetLoad: estimateLoad(durSec, 0.45),
      segments: [
        warmupSegment,
        {
          label: 'DB Goblet Squat',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10',
          restSec: 60,
          description:
            'Pegang 1 dumbbell di depan dada, turunkan pinggul sejajar lutut dengan punggung netral untuk menguatkan quadriceps dan glutes.',
        },
        {
          label: 'DB Romanian Deadlift',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10',
          restSec: 60,
          description:
            'Engsel pinggul ke belakang sambil menjaga lutut sedikit menekuk; fokus kekuatan hamstring dan glutes saat mendorong pinggul ke depan.',
        },
        {
          label: 'DB Reverse Lunge',
          zone: 'Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '8/kaki',
          restSec: 60,
          description:
            'Langkahkan satu kaki ke belakang sambil memegang dumbbell di samping tubuh; melatih stabilitas unilateral saat fase menapak.',
        },
        {
          label: 'Single-Leg DB Calf Raise',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '12/kaki',
          restSec: 45,
          description:
            'Angkat tumit perlahan dengan satu kaki dan kontrol fase turun 2 detik untuk ketahanan betis serta tendon Achilles.',
        },
        {
          label: 'DB Floor Press / Push-Up',
          zone: 'Z1-Z2',
          category: 'upper_push',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10-12',
          restSec: 60,
          description:
            'Dorong dumbbell dari posisi siku menyentuh lantai (atau push-up terkontrol) guna menjaga kekuatan dada, bahu depan, dan ayunan lengan.',
        },
        {
          label: 'DB Overhead Shoulder Press',
          zone: 'Z1-Z2',
          category: 'upper_push',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10',
          restSec: 60,
          description:
            'Dorong dumbbell lurus ke atas kepala tanpa melengkungkan punggung bawah; menguatkan deltoid dan stabilitas bahu.',
        },
        {
          label: 'Dead Bug',
          zone: 'Z1',
          category: 'core',
          equipment: 'bodyweight',
          sets: 2,
          reps: '12',
          restSec: 45,
          description:
            'Berbaring telentang dengan punggung bawah menempel di lantai, turunkan lengan dan kaki berlawanan secara bergantian untuk kontrol panggul.',
        },
        cooldownSegment,
      ],
      notes:
        'Fokus kekuatan tungkai dasar & dorong upper body; sisakan 2–3 repetisi cadangan (RIR 2–3).',
    };
  }

  if (variant === 'B') {
    const durSec = 2400;
    return {
      title: 'Strength B — Posterior Chain, Upper Pull & Core',
      targetDistanceM: null,
      targetDurationSec: durSec,
      targetPaceMinSec: null,
      targetPaceMaxSec: null,
      targetHrMin,
      targetHrMax,
      targetLoad: estimateLoad(durSec, 0.45),
      segments: [
        warmupSegment,
        {
          label: 'Single-Leg DB RDL',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '8/kaki',
          restSec: 60,
          description:
            'Bertumpu pada satu kaki dengan panggul sejajar, turunkan dumbbell ke arah tulang kering untuk melatih keseimbangan dan rantai posterior.',
        },
        {
          label: 'DB Glute Bridge',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '12',
          restSec: 60,
          description:
            'Letakkan dumbbell di atas lipatan pinggul lalu dorong tumit ke lantai hingga pinggul lurus, mengaktifkan gluteus maximus tanpa membebani punggung.',
        },
        {
          label: 'DB Lateral Lunge / Step-Up',
          zone: 'Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '8/kaki',
          restSec: 60,
          description:
            'Melangkah ke samping atau naik ke bangku rendah dengan kontrol lutut agar stabilitas lateral pinggul tetap terjaga.',
        },
        {
          label: 'DB Bent-Over Row',
          zone: 'Z1-Z2',
          category: 'upper_pull',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10-12',
          restSec: 60,
          description:
            'Condongkan badan 45 derajat dengan punggung rata, tarik dumbbell ke arah pinggul untuk menguatkan otot punggung atas dan postur tegak.',
        },
        {
          label: 'DB Hammer Curl / Rear Delt Fly',
          zone: 'Z1',
          category: 'upper_pull',
          equipment: 'dumbbell',
          sets: 2,
          reps: '12',
          restSec: 45,
          description:
            'Kombinasikan tarikan lengan netral dan bukaan bahu belakang ringan untuk mencegah bahu membungkuk saat kelelahan di akhir lari.',
        },
        {
          label: "DB Farmer's Carry",
          zone: 'Z1-Z2',
          category: 'core',
          equipment: 'dumbbell',
          sets: 2,
          reps: '35"',
          restSec: 45,
          description:
            'Berjalan tegak membawa sepasang dumbbell di kedua sisi sambil mengunci core dan bahu; melatih kekuatan grip serta stabilitas anti-tilt.',
        },
        {
          label: 'Side Plank',
          zone: 'Z1',
          category: 'core',
          equipment: 'bodyweight',
          sets: 2,
          reps: '30"/sisi',
          restSec: 45,
          description:
            'Tahan garis lurus tubuh di atas lengan bawah untuk menguatkan obliques dan gluteus medius pencegah drop pinggul.',
        },
        cooldownSegment,
      ],
      notes:
        'Fokus rantai posterior, postur punggung & stabilitas core; jaga tempo terkontrol dan RIR 2–3.',
    };
  }

  if (variant === 'C') {
    const durSec = 2100;
    return {
      title: 'Strength C — Full-Body Runner Power & Posture',
      targetDistanceM: null,
      targetDurationSec: durSec,
      targetPaceMinSec: null,
      targetPaceMaxSec: null,
      targetHrMin,
      targetHrMax,
      targetLoad: estimateLoad(durSec, 0.45),
      segments: [
        warmupSegment,
        {
          label: 'Light DB Squat-to-Press',
          zone: 'Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '8',
          restSec: 60,
          description:
            'Turun ke squat dangkal lalu dorong dumbbell ke atas dengan cepat namun terkontrol untuk koordinasi power tungkai dan tubuh atas.',
        },
        {
          label: 'DB Split Squat',
          zone: 'Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '8/kaki',
          restSec: 60,
          description:
            'Posisi split statis dengan penurunan vertikal terkontrol guna menjaga kekuatan paha tanpa memicu DOMS berlebih menjelang race.',
        },
        {
          label: 'Single-Arm DB Row',
          zone: 'Z1-Z2',
          category: 'upper_pull',
          equipment: 'dumbbell',
          sets: 3,
          reps: '10/sisi',
          restSec: 60,
          description:
            'Tarik dumbbell satu tangan dengan torso stabil anti-rotasi untuk menjaga kekuatan punggung dan efisiensi ayunan lengan.',
        },
        {
          label: 'DB Calf Raise',
          zone: 'Z1-Z2',
          category: 'lower',
          equipment: 'dumbbell',
          sets: 3,
          reps: '12',
          restSec: 45,
          description:
            'Dorong kedua tumit ke atas dengan beban dumbbell ringan untuk menjaga elastisitas dan kekakuan pegas betis.',
        },
        {
          label: 'Plank Shoulder Tap',
          zone: 'Z1-Z2',
          category: 'core',
          equipment: 'bodyweight',
          sets: 3,
          reps: '12',
          restSec: 45,
          description:
            'Dari posisi high plank, sentuh bahu berlawanan bergantian tanpa menggoyangkan pinggul untuk mengunci stabilitas torso.',
        },
        cooldownSegment,
      ],
      notes:
        'Fase Peak: beban moderat-ringan, eksekusi eksplosif rapi tanpa kelelahan otot berat (RIR 3).',
    };
  }

  // Variant D — Deload Mobility & Light Full-Body
  const durSec = 1800;
  return {
    title: 'Strength D — Deload Mobility & Light Full-Body',
    targetDistanceM: null,
    targetDurationSec: durSec,
    targetPaceMinSec: null,
    targetPaceMaxSec: null,
    targetHrMin,
    targetHrMax,
    targetLoad: estimateLoad(durSec, 0.45),
    segments: [
      warmupSegment,
      {
        label: 'Glute Bridge',
        zone: 'Z1',
        category: 'lower',
        equipment: 'bodyweight',
        sets: 2,
        reps: '12',
        restSec: 45,
        description:
          'Aktivasi glutes tanpa beban tambahan sambil menahan puncak gerakan 1 detik untuk menjaga pola ekstensi pinggul.',
      },
      {
        label: 'Eccentric Calf Raise',
        zone: 'Z1',
        category: 'lower',
        equipment: 'bodyweight',
        sets: 2,
        reps: '12',
        restSec: 45,
        description:
          'Naik dengan dua kaki dan turunkan tumit perlahan 3 detik untuk pemulihan jaringan betis dan tendon Achilles.',
      },
      {
        label: 'Light DB Row & Shoulder Press',
        zone: 'Z1',
        category: 'upper_pull',
        equipment: 'dumbbell',
        sets: 2,
        reps: '10',
        restSec: 60,
        description:
          'Kombinasi tarikan punggung dan dorongan bahu dengan dumbbell ringan guna menjaga mobilitas sendi bahu dan postur lari.',
      },
      {
        label: 'Dead Bug',
        zone: 'Z1',
        category: 'core',
        equipment: 'bodyweight',
        sets: 2,
        reps: '10',
        restSec: 45,
        description:
          'Gerakan core ringan dengan napas teratur untuk menjaga koordinasi lumbopelvic selama minggu deload.',
      },
      {
        label: "Pendinginan & Hip Mobility 5'",
        durationSec: 300,
        zone: 'Z1',
        category: 'cooldown',
        equipment: 'bodyweight',
        description:
          'Kombinasi 90/90 hip switch, peregangan hip flexor, dan calf stretch untuk mempercepat pemulihan minggu deload.',
      },
    ],
    notes:
      'Minggu Deload: fokus aktivasi ringan, mobilitas pinggul & pergelangan kaki tanpa mengejar beban berat.',
  };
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
  targetTimeSec?: number | null,
  isDeload?: boolean,
  strengthOrdinal?: 0 | 1,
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

  if (sessionType === 'strength') {
    const variant: StrengthTemplateVariant = isDeload
      ? 'D'
      : phase === 'peak'
        ? 'C'
        : strengthOrdinal === 1
          ? 'B'
          : 'A';
    return buildStrengthSessionTemplate(variant, lthr);
  }

  if (sessionType === 'race') {
    const hasGoal = Boolean(targetTimeSec && targetTimeSec > 0 && distanceM > 0);
    const goalPaceSec = hasGoal
      ? Math.round(targetTimeSec! / (distanceM / 1000))
      : null;
    const durSec = hasGoal
      ? Math.round(targetTimeSec!)
      : estimateDuration(distanceM, paces.marathon);
    return {
      title: `Race Day: ${eventName}`,
      targetDistanceM: Math.round(distanceM),
      targetDurationSec: durSec,
      targetPaceMinSec: goalPaceSec
        ? Math.max(120, goalPaceSec - 5)
        : paces.threshold,
      targetPaceMaxSec: goalPaceSec ? goalPaceSec + 5 : paces.marathon,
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

function buildCalendarWeekBuckets(
  startDate: string,
  eventDate: string,
): string[][] {
  const buckets: string[][] = [];
  let cursor = startDate;

  while (cursor <= eventDate) {
    const dow = getDayOfWeekUtc(cursor); // 0=Sun..6=Sat
    const daysUntilSunday = (7 - dow) % 7;
    const weekDates: string[] = [];
    for (let d = 0; d <= daysUntilSunday; d++) {
      const dateStr = addDaysUtc(cursor, d);
      if (dateStr <= eventDate) {
        weekDates.push(dateStr);
      }
    }
    if (weekDates.length === 0) break;
    buckets.push(weekDates);
    cursor = addDaysUtc(weekDates[weekDates.length - 1], 1);
  }

  return buckets;
}

export function generateTrainingBlock(
  input: GenerateTrainingBlockInput,
): GeneratedTrainingBlock {
  const weekBuckets = buildCalendarWeekBuckets(input.startDate, input.eventDate);
  const totalWeeks = Math.max(1, weekBuckets.length);
  const trainingDays = Math.min(7, Math.max(3, Math.round(input.trainingDaysPerWeek)));
  const initialKm = Math.max(10, input.initialWeeklyVolumeKm);

  const { vdot, paces, fitnessGapWarning } = resolveVdotAndPaces(input);

  // Norwegian Safety Guard (TRD §5.1) + Fitness Gap Warning (informatif)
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
  if (fitnessGapWarning) {
    riskWarnings.push(fitnessGapWarning);
  }

  const lthr = input.lthr ?? DEFAULT_LTHR;
  const hrMax = input.hrMax ?? DEFAULT_HR_MAX;
  const weekPhases = computePhaseSchedule(totalWeeks);

  const sessions: GeneratedPlannedSession[] = [];
  const weeklySummary: WeeklyVolumeSummary[] = [];

  let prevBuildVolumeKm = initialKm;
  let prevWeekWasQualityEnd = false;

  for (let w = 0; w < weekBuckets.length; w++) {
    const weekDates = weekBuckets[w];
    const weekStart = weekDates[0];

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

    const effectiveTrainingDays =
      w === 0 && weekDates.length < 7
        ? weekDates.length <= 4
          ? Math.max(1, Math.min(trainingDays, Math.round((trainingDays * weekDates.length) / 7)))
          : Math.min(trainingDays, weekDates.length)
        : Math.min(trainingDays, weekDates.length);

    const qualityQueue = isDeload
      ? (['long'] as SessionType[])
      : getMethodologyQualityTypes(input.methodology, phase, effectiveTrainingDays);

    const assigned = assignWeekSessionTypes(
      weekDates,
      effectiveTrainingDays,
      input.longRunDayOfWeek,
      qualityQueue,
      prevWeekWasQualityEnd,
      input.eventDate,
    );

    const weekDistanceM = targetWeekKm * 1000;
    const hasRace = assigned.some((s) => s.type === 'race');

    // Pada race week dengan budget ringan, pangkas kelebihan sesi easy agar tidak membengkak
    if (hasRace && weekDistanceM <= input.eventDistanceM + 6000) {
      let nonRaceCount = assigned.filter(
        (s) => s.type !== 'rest' && s.type !== 'race',
      ).length;
      if (nonRaceCount > 2) {
        // Pangkas dari belakang (kecuali sehari sebelum race jika perlu, atau easy terlebih dahulu)
        for (let i = assigned.length - 1; i >= 0 && nonRaceCount > 2; i--) {
          if (assigned[i].type === 'easy') {
            assigned[i].type = 'rest';
            nonRaceCount--;
          }
        }
        for (let i = assigned.length - 1; i >= 0 && nonRaceCount > 2; i--) {
          if (assigned[i].type !== 'rest' && assigned[i].type !== 'race') {
            assigned[i].type = 'rest';
            nonRaceCount--;
          }
        }
      }
    }

    // Tempatkan 1–2 sesi Strength di hari non-lari pada fase Base/Build/Peak
    if (
      input.includeStrength !== false &&
      phase !== 'taper' &&
      phase !== 'recovery'
    ) {
      const dayBeforeEvent = addDaysUtc(input.eventDate, -1);
      const restIndices: number[] = [];
      for (let i = 0; i < assigned.length; i++) {
        if (assigned[i].type === 'rest' && assigned[i].date !== dayBeforeEvent) {
          restIndices.push(i);
        }
      }
      // Sisakan minimal 1 hari rest penuh
      const maxStrength =
        restIndices.length >= 3 && !isDeload
          ? 2
          : restIndices.length >= 2
            ? 1
            : 0;
      if (maxStrength === 1) {
        assigned[restIndices[0]].type = 'strength';
      } else if (maxStrength === 2) {
        assigned[restIndices[0]].type = 'strength';
        assigned[restIndices[restIndices.length - 1]].type = 'strength';
      }
    }

    const activeRunSlots = assigned.filter(
      (a) => a.type !== 'rest' && a.type !== 'strength',
    );
    const nonRaceSlots = activeRunSlots.filter((s) => s.type !== 'race');

    // Alokasikan jarak proporsional per tipe sesi lari
    const weights = activeRunSlots.map((slot) => {
      if (slot.type === 'race') return 0;
      if (slot.type === 'long') return 1.65;
      if (slot.type === 'threshold' || slot.type === 'interval') return 1.15;
      return 0.85;
    });
    const totalWeight = weights.reduce<number>((s, v) => s + v, 0);
    const minNonRaceDistM = hasRace ? 2000 : 3000;
    const nonRaceBudgetM = hasRace
      ? Math.max(
          nonRaceSlots.length * minNonRaceDistM,
          weekDistanceM - input.eventDistanceM,
        )
      : weekDistanceM;

    let runIdx = 0;
    let strengthOrdinal = 0;
    let actualWeekDistanceM = 0;
    for (const slot of assigned) {
      let sessionDistM = 0;
      if (slot.type === 'race') {
        sessionDistM = input.eventDistanceM;
      } else if (slot.type !== 'rest' && slot.type !== 'strength') {
        const wVal = weights[runIdx] ?? 1;
        sessionDistM =
          totalWeight > 0 ? (nonRaceBudgetM * wVal) / totalWeight : 5000;
        sessionDistM = Math.max(
          minNonRaceDistM,
          Math.round(sessionDistM / 100) * 100,
        );
      }
      if (slot.type !== 'rest' && slot.type !== 'strength') {
        runIdx++;
      }
      actualWeekDistanceM += sessionDistM;

      const currentStrengthOrdinal: 0 | 1 | undefined =
        slot.type === 'strength'
          ? strengthOrdinal === 0
            ? 0
            : 1
          : undefined;
      if (slot.type === 'strength') {
        strengthOrdinal += 1;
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
        input.targetTimeSec,
        isDeload,
        currentStrengthOrdinal,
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
      plannedDistanceKm: Math.round((actualWeekDistanceM / 1000) * 10) / 10,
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
