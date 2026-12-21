import { ZoneSecondsMap } from '../../../database/schema';

export type TrainingMethodology =
  | 'threshold'
  | 'polarized'
  | 'pyramidal'
  | 'norwegian'
  | 'daniels'
  | 'base';

export type BlockPhase = 'base' | 'build' | 'peak' | 'taper' | 'recovery';

export type SessionType =
  | 'easy'
  | 'threshold'
  | 'interval'
  | 'long'
  | 'strength'
  | 'rest'
  | 'race';

export type SessionStatus =
  | 'scheduled'
  | 'completed'
  | 'shifted'
  | 'skipped'
  | 'needs_confirmation';

export type StrengthSegmentCategory =
  | 'warmup'
  | 'lower'
  | 'upper_push'
  | 'upper_pull'
  | 'core'
  | 'cooldown';

export type StrengthSegmentEquipment = 'dumbbell' | 'bodyweight';

export interface PlanSessionSegment {
  label: string;
  durationSec?: number;
  distanceM?: number;
  targetPaceMinSec?: number;
  targetPaceMaxSec?: number;
  zone?: string;
  category?: StrengthSegmentCategory;
  equipment?: StrengthSegmentEquipment;
  sets?: number;
  reps?: string;
  restSec?: number;
  description?: string;
}

export interface GeneratedPlannedSession {
  scheduledDate: string; // YYYY-MM-DD
  phase: BlockPhase;
  sessionType: SessionType;
  title: string;
  targetDistanceM: number | null;
  targetDurationSec: number | null;
  targetPaceMinSec: number | null;
  targetPaceMaxSec: number | null;
  targetHrMin: number | null;
  targetHrMax: number | null;
  targetLoad: number | null;
  segments: PlanSessionSegment[];
  notes: string | null;
}

export interface GenerateTrainingBlockInput {
  eventName: string;
  eventDistanceM: number;
  eventDate: string; // YYYY-MM-DD
  startDate: string; // YYYY-MM-DD
  targetTimeSec?: number | null;
  methodology: TrainingMethodology;
  trainingDaysPerWeek: number; // 3..7
  longRunDayOfWeek: number; // 0=Sun..6=Sat
  initialWeeklyVolumeKm: number;
  currentCtl: number;
  thresholdPaceSec?: number | null;
  lthr?: number | null;
  hrMax?: number | null;
  vdot?: number | null;
  includeStrength?: boolean;
}

export interface WeeklyVolumeSummary {
  weekIndex: number;
  startDate: string;
  phase: BlockPhase;
  isDeload: boolean;
  plannedDistanceKm: number;
  sessionCount: number;
}

export interface GeneratedTrainingBlock {
  methodology: TrainingMethodology;
  requiresRiskConfirmation: boolean;
  riskWarnings: string[];
  vdotUsed: number;
  phases: Array<{
    phase: BlockPhase;
    weeks: number;
  }>;
  weeklySummary: WeeklyVolumeSummary[];
  sessions: GeneratedPlannedSession[];
  recoveryEndDate: string;
}

export interface MatchCandidateActivity {
  id: string;
  sportType?: string | null;
  distanceM: number;
  movingSec: number;
  zoneSeconds: ZoneSecondsMap | null;
}

export interface MatchTargetSession {
  id: string;
  sessionType: SessionType;
  targetDistanceM: number | null;
  targetDurationSec: number | null;
}

export interface ActivityMatchScoreResult {
  activityId: string;
  score: number;
  distanceFit: number;
  durationFit: number;
  zoneFit: number;
}

export interface DayMatchResolution {
  linkedActivityId: string | null;
  extraActivityIds: string[];
  scores: ActivityMatchScoreResult[];
}

export interface ShiftableSession {
  id: string;
  scheduledDate: string;
  phase: BlockPhase;
  sessionType: SessionType;
  title: string;
  targetDistanceM: number | null;
  targetDurationSec: number | null;
  targetPaceMinSec: number | null;
  targetPaceMaxSec: number | null;
  targetHrMin: number | null;
  targetHrMax: number | null;
  targetLoad: number | null;
  segments: PlanSessionSegment[] | null;
  notes: string | null;
  status: SessionStatus;
  linkedActivityId: string | null;
}

export interface AutoShiftResult {
  shifted: boolean;
  reason: string;
  missedSessionId: string;
  targetSessionId: string | null;
  shiftedToDate: string | null;
  updatedSessions: ShiftableSession[];
}
