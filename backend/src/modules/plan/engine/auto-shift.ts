import { addDaysUtc, isQualitySessionType } from './block-generator';
import { AutoShiftResult, ShiftableSession } from './types';

function cloneSession(s: ShiftableSession): ShiftableSession {
  return {
    ...s,
    segments: s.segments ? s.segments.map((seg) => ({ ...seg })) : null,
  };
}

/**
 * Menggeser sesi terlewat ke slot hari kosong (rest) atau easy terdekat ke depan
 * tanpa melanggar aturan no back-to-back quality sessions (TRD §5.3).
 */
export function computeAutoShift(
  sessions: ShiftableSession[],
  missedSessionId: string,
  todayDate: string,
): AutoShiftResult {
  const cloned = sessions.map(cloneSession);
  const missed = cloned.find((s) => s.id === missedSessionId);

  if (!missed) {
    return {
      shifted: false,
      reason: 'Sesi yang akan digeser tidak ditemukan.',
      missedSessionId,
      targetSessionId: null,
      shiftedToDate: null,
      updatedSessions: cloned,
    };
  }

  if (missed.sessionType === 'rest' || missed.sessionType === 'race') {
    return {
      shifted: false,
      reason: `Sesi bertipe '${missed.sessionType}' tidak dapat digeser.`,
      missedSessionId,
      targetSessionId: null,
      shiftedToDate: null,
      updatedSessions: cloned,
    };
  }

  const nextDayAfterMissed = addDaysUtc(missed.scheduledDate, 1);
  const minTargetDate =
    todayDate > nextDayAfterMissed ? todayDate : nextDayAfterMissed;

  const byDate = new Map<string, ShiftableSession>();
  for (const s of cloned) {
    byDate.set(s.scheduledDate, s);
  }

  const raceSession = cloned.find((s) => s.sessionType === 'race');
  const maxDate = raceSession ? raceSession.scheduledDate : null;

  const isMissedQuality = isQualitySessionType(missed.sessionType);

  const candidates = cloned
    .filter((s) => {
      if (s.scheduledDate < minTargetDate) return false;
      if (maxDate && s.scheduledDate >= maxDate) return false;
      if (s.phase === 'recovery') return false;
      if (s.status !== 'scheduled') return false;
      if (s.linkedActivityId !== null) return false;
      if (s.sessionType !== 'rest' && s.sessionType !== 'easy') return false;

      if (isMissedQuality) {
        const prev = byDate.get(addDaysUtc(s.scheduledDate, -1));
        const next = byDate.get(addDaysUtc(s.scheduledDate, 1));
        const prevQuality =
          prev &&
          prev.id !== missed.id &&
          (prev.status === 'scheduled' || prev.status === 'completed') &&
          isQualitySessionType(prev.sessionType);
        const nextQuality =
          next &&
          next.id !== missed.id &&
          (next.status === 'scheduled' || next.status === 'completed') &&
          isQualitySessionType(next.sessionType);
        if (prevQuality || nextQuality) return false;
      }

      return true;
    })
    .sort((a, b) => a.scheduledDate.localeCompare(b.scheduledDate));

  const target = candidates[0];
  if (!target) {
    return {
      shifted: false,
      reason:
        'Tidak ada slot hari kosong/easy yang aman sebelum hari race tanpa melanggar aturan no back-to-back quality.',
      missedSessionId,
      targetSessionId: null,
      shiftedToDate: null,
      updatedSessions: cloned,
    };
  }

  const replacedDistM = target.targetDistanceM ?? 0;
  const addedDistM = Math.max(0, (missed.targetDistanceM ?? 0) - replacedDistM);

  target.sessionType = missed.sessionType;
  target.title = missed.title;
  target.targetDistanceM = missed.targetDistanceM;
  target.targetDurationSec = missed.targetDurationSec;
  target.targetPaceMinSec = missed.targetPaceMinSec;
  target.targetPaceMaxSec = missed.targetPaceMaxSec;
  target.targetHrMin = missed.targetHrMin;
  target.targetHrMax = missed.targetHrMax;
  target.targetLoad = missed.targetLoad;
  target.segments = missed.segments
    ? missed.segments.map((seg) => ({ ...seg }))
    : null;
  target.notes = missed.notes;

  missed.status = 'shifted';
  missed.notes = missed.notes
    ? `${missed.notes} (Digeser ke ${target.scheduledDate})`
    : `Digeser ke ${target.scheduledDate}`;

  // Sesuaikan beban sesi easy lain di minggu target agar volume tidak melonjak
  if (addedDistM > 0) {
    const windowStart = addDaysUtc(target.scheduledDate, -3);
    const windowEnd = addDaysUtc(target.scheduledDate, 3);
    const easyNeighbors = cloned.filter(
      (s) =>
        s.id !== target.id &&
        s.id !== missed.id &&
        s.status === 'scheduled' &&
        s.sessionType === 'easy' &&
        s.scheduledDate >= windowStart &&
        s.scheduledDate <= windowEnd &&
        (s.targetDistanceM ?? 0) > 3500,
    );

    if (easyNeighbors.length > 0) {
      const trimEach = Math.round(addedDistM / easyNeighbors.length);
      for (const easy of easyNeighbors) {
        const currentDist = easy.targetDistanceM ?? 0;
        const nextDist = Math.max(3000, currentDist - trimEach);
        if (currentDist > 0 && easy.targetDurationSec) {
          const ratio = nextDist / currentDist;
          easy.targetDurationSec = Math.max(
            900,
            Math.round(easy.targetDurationSec * ratio),
          );
          if (easy.targetLoad !== null) {
            easy.targetLoad = Math.round(easy.targetLoad * ratio * 100) / 100;
          }
        }
        easy.targetDistanceM = nextDist;
      }
    }
  }

  return {
    shifted: true,
    reason: `Sesi digeser ke ${target.scheduledDate}.`,
    missedSessionId: missed.id,
    targetSessionId: target.id,
    shiftedToDate: target.scheduledDate,
    updatedSessions: cloned,
  };
}
