import {
  StreamPreviewPayload,
  ZoneSecondsMap,
} from '../../../database/schema';
import { RawStreams } from '../../integrations/providers/data-provider.interface';
import { ColumnarStreamFile } from '../../integrations/storage/stream-storage.interface';

export type ZoneModel =
  | 'threshold_pace'
  | 'daniels_vdot'
  | 'event_based'
  | 'hr_zones';

export type HrZoneMethod = 'friel_lthr' | 'karvonen_hrr';

export type ZoneKey = 'z1' | 'z2' | 'z3' | 'z4' | 'z5';
export type HrZoneKey = ZoneKey | 'z5a' | 'z5b' | 'z5c';
export type ZoneNumber = 1 | 2 | 3 | 4 | 5;
export type SexForTrimp = 'male' | 'female' | 'neutral';
export type PbBucket = '1k' | '5k' | '10k' | 'hm' | 'fm';
export type FormStatus = 'segar' | 'optimal' | 'lelah';
export type ReadinessStatus = 'optimal' | 'cukup' | 'perlu_pulih';
export type AppMode = 'free' | 'training' | 'recovery' | 'jeda';

export interface UserMetricsConfig {
  zoneModel: ZoneModel;
  thresholdPaceSec?: number | null;
  lthr?: number | null;
  hrMax?: number | null;
  restingHr?: number | null;
  vdot?: number | null;
  targetRaceDistanceM?: number | null;
  targetRaceTimeSec?: number | null;
  hrZoneMethod?: HrZoneMethod;
  sexForTrimp?: SexForTrimp;
}

export interface NormalizedStream {
  timeSec: number[];
  lat: Array<number | null>;
  lng: Array<number | null>;
  altM: Array<number | null>;
  velocityRawMps: Array<number | null>;
  velocitySmoothMps: Array<number | null>;
  paceSec: Array<number | null>;
  hr: Array<number | null>;
  cadence: Array<number | null>;
  movingMask: boolean[];
  cumulativeDistanceM: number[];
  elapsedSec: number;
  movingSec: number;
  totalDistanceM: number;
  hasHeartRate: boolean;
  validHrCoverageRatio: number;
}

export interface PaceZoneRange {
  zone: ZoneKey;
  label: string;
  minVelocityMps: number;
  maxVelocityMps: number | null;
  minPaceSecPerKm: number | null; // fastest pace (lower sec/km)
  maxPaceSecPerKm: number | null; // slowest pace (higher sec/km)
}

export interface HrZoneRange {
  zone: HrZoneKey;
  label: string;
  minHr: number;
  maxHr: number | null;
}

export interface ZoneBoundaries {
  model: ZoneModel;
  thresholdVelocityMps: number;
  thresholdPaceSec: number;
  vdot: number | null;
  lthr: number;
  hrMax: number;
  restingHr: number;
  hrMethod: HrZoneMethod;
  paceZones: PaceZoneRange[];
  hrZones: HrZoneRange[];
}

export interface ZoneClassificationResult {
  zoneSeconds: ZoneSecondsMap;
  boundaries: ZoneBoundaries;
  usedPaceFallback: boolean;
}

export interface GapNgpResult {
  gapVelocityMps: Array<number | null>;
  avgGapPaceSec: number | null;
  ngpMps: number | null;
  ngpSec: number | null;
  elevGainM: number;
  elevLossM: number;
}

export interface DetectedPb {
  bucket: PbBucket;
  targetDistanceM: number;
  elapsedSec: number;
  startSec: number;
  endSec: number;
}

export interface HrDriftEfResult {
  hrDriftPct: number | null;
  efficiencyFactor: number | null;
  isAerobicEfEligible: boolean;
  driftStartKm: number | null;
}

export interface ActivityMetricsResult {
  normalized: NormalizedStream;
  columnarStream: ColumnarStreamFile;
  streamPreview: StreamPreviewPayload;
  elapsedSec: number;
  movingSec: number;
  distanceM: number;
  avgPaceSec: number | null;
  gapSec: number | null;
  ngpSec: number | null;
  ngpMps: number | null;
  intensityFactor: number | null;
  avgHr: number | null;
  maxHr: number | null;
  avgCadence: number | null;
  elevGainM: number | null;
  rtss: number;
  hrtss: number | null;
  hrDriftPct: number | null;
  efficiencyFactor: number | null;
  isAerobicEfEligible: boolean;
  driftStartKm: number | null;
  zoneSeconds: ZoneSecondsMap;
  boundaries: ZoneBoundaries;
  isEstimated: boolean;
  recoveryHours: number;
  detectedPbs: DetectedPb[];
}

export interface DailyLoadPoint {
  date: string; // YYYY-MM-DD (UTC)
  load: number;
}

export interface PmcDay {
  date: string;
  dailyLoad: number;
  ctlBefore: number;
  atlBefore: number;
  ctl: number;
  atl: number;
  tsb: number;
}

export interface ReadinessResult {
  score: number;
  status: ReadinessStatus;
  statusLabel: string;
  tsbComponent: number;
  sleepComponent: number | null;
  rhrComponent: number | null;
  usedFallbackWeights: boolean;
}

export type { RawStreams, ColumnarStreamFile, StreamPreviewPayload, ZoneSecondsMap };
