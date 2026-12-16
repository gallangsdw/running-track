export type ExternalSource =
  | 'intervals_icu'
  | 'file_import'
  | 'health_connect'
  | 'huawei_direct';

export type SportType = 'Run' | 'TrailRun' | 'VirtualRun' | 'Strength' | 'Other';

export interface RawLap {
  lapIndex: number;
  distanceM: number;
  durationSec: number;
  avgPaceSec?: number | null;
  avgHr?: number | null;
  elevGainM?: number | null;
  avgCadence?: number | null;
}

export interface RawStreams {
  time: number[];
  latlng?: Array<[number, number] | null>;
  altitude?: Array<number | null>;
  velocity?: Array<number | null>;
  heartrate?: Array<number | null>;
  cadence?: Array<number | null>;
}

export interface RawActivityPayload {
  externalId: string;
  source: ExternalSource;
  title?: string | null;
  startedAt: Date;
  elapsedSec: number;
  movingSec: number;
  distanceM: number;
  elevationGainM?: number | null;
  avgHr?: number | null;
  maxHr?: number | null;
  avgCadence?: number | null;
  sportType: SportType;
  hasHeartRate: boolean;
  laps: RawLap[];
  streams: RawStreams;
}

export interface RawWellnessDay {
  date: string; // YYYY-MM-DD
  sleepScore?: number | null;
  sleepSec?: number | null;
  rhr?: number | null;
  vo2max?: number | null;
  hrvRmssd?: number | null;
}

export interface ProviderCredentials {
  athleteId: string;
  authMode: 'api_key' | 'oauth2';
  apiKey?: string;
  accessToken?: string;
}

export interface ProviderFetchActivitiesResult {
  activities: RawActivityPayload[];
  stravaRestrictedCount: number;
  warnings: string[];
}

export interface DataProvider {
  readonly providerName: string;
  fetchActivities(
    credentials: ProviderCredentials,
    range: { oldest: string; newest: string },
  ): Promise<ProviderFetchActivitiesResult>;
  fetchWellness(
    credentials: ProviderCredentials,
    range: { oldest: string; newest: string },
  ): Promise<RawWellnessDay[]>;
  verifyWebhook?(
    headers: Record<string, string | string[] | undefined>,
    expectedSecret: string,
  ): boolean;
}
