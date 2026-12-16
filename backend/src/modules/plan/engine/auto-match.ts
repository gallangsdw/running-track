import { ZoneSecondsMap } from '../../../database/schema';
import {
  ActivityMatchScoreResult,
  DayMatchResolution,
  MatchCandidateActivity,
  MatchTargetSession,
  SessionType,
} from './types';

function clamp01(v: number): number {
  return Math.max(0, Math.min(1, v));
}

function round4(v: number): number {
  return Math.round(v * 10_000) / 10_000;
}

function getTargetZoneKeys(sessionType: SessionType): Array<keyof ZoneSecondsMap> {
  switch (sessionType) {
    case 'easy':
    case 'long':
      return ['z1', 'z2'];
    case 'threshold':
      return ['z4'];
    case 'interval':
      return ['z4', 'z5'];
    case 'race':
      return ['z3', 'z4', 'z5'];
    case 'strength':
      return ['z1', 'z2', 'z3'];
    case 'rest':
    default:
      return ['z1'];
  }
}

export function computeMatchScore(
  activity: MatchCandidateActivity,
  session: MatchTargetSession,
): ActivityMatchScoreResult {
  const distanceFit =
    session.targetDistanceM && session.targetDistanceM > 0
      ? clamp01(
          1 -
            Math.abs(activity.distanceM - session.targetDistanceM) /
              session.targetDistanceM,
        )
      : 0.5;

  const durationFit =
    session.targetDurationSec && session.targetDurationSec > 0
      ? clamp01(
          1 -
            Math.abs(activity.movingSec - session.targetDurationSec) /
              session.targetDurationSec,
        )
      : 0.5;

  let zoneFit = 0.5;
  if (activity.zoneSeconds) {
    const zs = activity.zoneSeconds;
    const total = zs.z1 + zs.z2 + zs.z3 + zs.z4 + zs.z5;
    if (total > 0) {
      const targetKeys = getTargetZoneKeys(session.sessionType);
      const targetSum = targetKeys.reduce((sum, key) => sum + (zs[key] ?? 0), 0);
      zoneFit = clamp01(targetSum / total);
    }
  }

  const score =
    session.sessionType === 'strength'
      ? round4(0.7 * durationFit + 0.3 * zoneFit)
      : round4(0.5 * distanceFit + 0.3 * durationFit + 0.2 * zoneFit);

  return {
    activityId: activity.id,
    score,
    distanceFit: round4(distanceFit),
    durationFit: round4(durationFit),
    zoneFit: round4(zoneFit),
  };
}

/**
 * Aturan 2 Lari/Hari (TRD §5.2):
 * Hanya 1 aktivitas dengan MatchScore tertinggi yang tertaut ke sesi rencana;
 * aktivitas lainnya di hari yang sama otomatis menjadi 'extra' (Tambahan).
 */
export function resolveDayActivityMatches(
  session: MatchTargetSession | null,
  candidates: MatchCandidateActivity[],
): DayMatchResolution {
  if (candidates.length === 0) {
    return {
      linkedActivityId: null,
      extraActivityIds: [],
      scores: [],
    };
  }

  if (!session || session.sessionType === 'rest') {
    return {
      linkedActivityId: null,
      extraActivityIds: candidates.map((c) => c.id),
      scores: [],
    };
  }

  const eligibleCandidates = candidates.filter((c) => {
    const isStrengthAct = c.sportType === 'Strength';
    return session.sessionType === 'strength' ? isStrengthAct : !isStrengthAct;
  });

  if (eligibleCandidates.length === 0) {
    return {
      linkedActivityId: null,
      extraActivityIds: candidates.map((c) => c.id),
      scores: [],
    };
  }

  const scores = eligibleCandidates
    .map((candidate) => computeMatchScore(candidate, session))
    .sort((a, b) => {
      if (b.score !== a.score) return b.score - a.score;
      return a.activityId.localeCompare(b.activityId);
    });

  const linkedActivityId = scores[0].activityId;
  const extraActivityIds = [
    ...scores.slice(1).map((s) => s.activityId),
    ...candidates
      .filter((c) => c.id !== linkedActivityId && !eligibleCandidates.some((e) => e.id === c.id))
      .map((c) => c.id),
  ];

  return {
    linkedActivityId,
    extraActivityIds,
    scores,
  };
}
