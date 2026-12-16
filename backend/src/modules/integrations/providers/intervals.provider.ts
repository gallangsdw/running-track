import { timingSafeEqual } from 'node:crypto';
import {
  BadRequestException,
  Inject,
  Injectable,
  Logger,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { isSupportedSport, mapSportType } from '../ingestion.utils';
import {
  DataProvider,
  ProviderCredentials,
  ProviderFetchActivitiesResult,
  RawActivityPayload,
  RawLap,
  RawStreams,
  RawWellnessDay,
} from './data-provider.interface';

export const STRAVA_WARNING_MESSAGE =
  'Aktivitas dari Strava terdeteksi dan tidak dapat ditarik oleh kebijakan API Strava. Hubungkan Huawei Health langsung ke Intervals.icu (bukan melalui Strava).';

interface IntervalsActivitySummary {
  id?: string | number;
  name?: string;
  start_date_local?: string;
  start_date?: string;
  type?: string;
  source?: string;
  _note?: string;
  distance?: number;
  elapsed_time?: number;
  moving_time?: number;
  total_elevation_gain?: number;
  average_heartrate?: number;
  max_heartrate?: number;
  average_cadence?: number;
}

interface IntervalsStreamEntry {
  type?: string;
  data?: unknown[];
  data2?: unknown[];
}

interface RawStreamEntry {
  data: unknown[];
  data2?: unknown[];
}

interface IntervalsIntervalEntry {
  distance?: number;
  elapsed_time?: number;
  moving_time?: number;
  average_speed?: number;
  average_heartrate?: number;
  total_elevation_gain?: number;
  average_cadence?: number;
}

interface IntervalsWellnessEntry {
  id?: string;
  restingHR?: number | null;
  sleepSecs?: number | null;
  sleepScore?: number | null;
  vo2max?: number | null;
  hrv?: number | null;
}

export interface IntervalsProviderOptions {
  baseUrl?: string;
  fetchFn?: typeof fetch;
  retryDelayMs?: number;
  maxRetries?: number;
  streamConcurrency?: number;
}

@Injectable()
export class IntervalsProvider implements DataProvider {
  readonly providerName = 'intervals_icu';
  private readonly logger = new Logger(IntervalsProvider.name);
  private readonly baseUrl: string;
  private readonly fetchFn: typeof fetch;
  private readonly retryDelayMs: number;
  private readonly maxRetries: number;
  private readonly streamConcurrency: number;

  constructor(
    @Optional() @Inject(ConfigService) configService?: ConfigService,
    @Optional() options?: IntervalsProviderOptions,
  ) {
    this.baseUrl = (
      options?.baseUrl ??
      configService?.get<string>('INTERVALS_BASE_URL') ??
      'https://intervals.icu/api/v1'
    ).replace(/\/+$/, '');
    this.fetchFn = options?.fetchFn ?? fetch;
    this.retryDelayMs = options?.retryDelayMs ?? 1000;
    this.maxRetries = options?.maxRetries ?? 3;
    this.streamConcurrency = options?.streamConcurrency ?? 3;
  }

  async validateCredentials(
    athleteId: string,
    apiKey: string,
  ): Promise<{ athleteId: string; name?: string }> {
    const cleanAthleteId = athleteId.trim();
    const cleanApiKey = apiKey.trim();
    if (!cleanAthleteId || !cleanApiKey) {
      throw new BadRequestException('athleteId dan apiKey Intervals.icu wajib diisi.');
    }

    const url = `${this.baseUrl}/athlete/${encodeURIComponent(cleanAthleteId)}`;
    const response = await this.fetchWithRetry(url, {
      headers: {
        Authorization: this.buildAuthHeader({
          athleteId: cleanAthleteId,
          authMode: 'api_key',
          apiKey: cleanApiKey,
        }),
        Accept: 'application/json',
      },
    });

    if (response.status === 401 || response.status === 403) {
      throw new UnauthorizedException(
        'Kredensial Intervals.icu tidak valid (API Key atau Athlete ID ditolak).',
      );
    }
    if (!response.ok) {
      throw new BadRequestException(
        `Gagal memverifikasi akun Intervals.icu (HTTP ${response.status}).`,
      );
    }

    const data = (await response.json()) as { id?: string | number; name?: string };
    return {
      athleteId: String(data.id ?? cleanAthleteId),
      name: data.name,
    };
  }

  async fetchActivities(
    credentials: ProviderCredentials,
    range: { oldest: string; newest: string },
  ): Promise<ProviderFetchActivitiesResult> {
    const url = `${this.baseUrl}/athlete/${encodeURIComponent(credentials.athleteId)}/activities?oldest=${encodeURIComponent(range.oldest)}&newest=${encodeURIComponent(range.newest)}`;
    const summaries = await this.requestJson<IntervalsActivitySummary[]>(
      url,
      credentials,
    );

    let stravaRestrictedCount = 0;
    const warnings: string[] = [];
    const eligible: IntervalsActivitySummary[] = [];

    for (const item of summaries) {
      if (this.isStravaRestricted(item)) {
        stravaRestrictedCount += 1;
        continue;
      }

      const sportType = mapSportType(item.type);
      if (!isSupportedSport(sportType) || !item.id) {
        continue;
      }

      eligible.push(item);
    }

    if (stravaRestrictedCount > 0) {
      warnings.push(STRAVA_WARNING_MESSAGE);
    }

    const activities = await this.mapWithConcurrency(
      eligible,
      this.streamConcurrency,
      async (summary) => this.buildRawActivity(summary, credentials),
    );

    return {
      activities: activities.filter(
        (item): item is RawActivityPayload => item !== null,
      ),
      stravaRestrictedCount,
      warnings,
    };
  }

  async fetchWellness(
    credentials: ProviderCredentials,
    range: { oldest: string; newest: string },
  ): Promise<RawWellnessDay[]> {
    const url = `${this.baseUrl}/athlete/${encodeURIComponent(credentials.athleteId)}/wellness?oldest=${encodeURIComponent(range.oldest)}&newest=${encodeURIComponent(range.newest)}`;
    const entries = await this.requestJson<IntervalsWellnessEntry[]>(
      url,
      credentials,
    );

    return entries
      .filter((entry) => Boolean(entry.id))
      .map((entry) => ({
        date: String(entry.id),
        rhr: this.toIntOrNull(entry.restingHR),
        sleepSec: this.toIntOrNull(entry.sleepSecs),
        sleepScore: this.toIntOrNull(entry.sleepScore),
        vo2max: entry.vo2max ?? null,
        hrvRmssd: entry.hrv ?? null,
      }));
  }

  verifyWebhook(
    headers: Record<string, string | string[] | undefined>,
    expectedSecret: string,
  ): boolean {
    if (!expectedSecret) {
      return false;
    }

    const candidateHeader =
      this.readHeader(headers, 'x-intervals-secret') ??
      this.readHeader(headers, 'x-webhook-secret') ??
      this.extractBearer(this.readHeader(headers, 'authorization'));

    if (!candidateHeader) {
      return false;
    }

    const a = Buffer.from(candidateHeader, 'utf8');
    const b = Buffer.from(expectedSecret, 'utf8');
    if (a.length !== b.length) {
      return false;
    }
    return timingSafeEqual(a, b);
  }

  private async buildRawActivity(
    summary: IntervalsActivitySummary,
    credentials: ProviderCredentials,
  ): Promise<RawActivityPayload | null> {
    const activityId = String(summary.id);
    const streams = await this.fetchStreams(activityId, credentials);
    const laps = await this.fetchLaps(activityId, credentials);

    const startedAtStr = summary.start_date ?? summary.start_date_local;
    const startedAt = startedAtStr ? new Date(startedAtStr) : new Date();
    if (Number.isNaN(startedAt.getTime())) {
      return null;
    }

    const hrValues = (streams.heartrate ?? []).filter(
      (v): v is number => v !== null && v > 0,
    );
    const hasHeartRate =
      hrValues.length > 0 || (summary.average_heartrate ?? 0) > 0;

    const avgHr =
      this.toIntOrNull(summary.average_heartrate) ??
      (hrValues.length > 0
        ? Math.round(hrValues.reduce((s, v) => s + v, 0) / hrValues.length)
        : null);

    const maxHr =
      this.toIntOrNull(summary.max_heartrate) ??
      (hrValues.length > 0 ? Math.round(Math.max(...hrValues)) : null);

    const cadValues = (streams.cadence ?? []).filter(
      (v): v is number => v !== null && v > 0,
    );
    const avgCadence =
      this.toIntOrNull(summary.average_cadence) ??
      (cadValues.length > 0
        ? Math.round(cadValues.reduce((s, v) => s + v, 0) / cadValues.length)
        : null);

    const elapsedSec = Math.max(
      1,
      Math.round(summary.elapsed_time ?? streams.time.length ?? 1),
    );
    const movingSec = Math.max(
      1,
      Math.round(summary.moving_time ?? elapsedSec),
    );

    return {
      externalId: activityId,
      source: 'intervals_icu',
      title: summary.name?.trim() || null,
      startedAt,
      elapsedSec,
      movingSec,
      distanceM: Number(summary.distance ?? 0),
      elevationGainM: summary.total_elevation_gain ?? null,
      avgHr,
      maxHr,
      avgCadence,
      sportType: mapSportType(summary.type),
      hasHeartRate,
      laps,
      streams,
    };
  }

  async fetchStreams(
    activityId: string,
    credentials: ProviderCredentials,
  ): Promise<RawStreams> {
    const url = `${this.baseUrl}/activity/${encodeURIComponent(activityId)}/streams.json?types=time,latlng,altitude,velocity_smooth,heartrate,cadence`;
    try {
      const payload = await this.requestJson<
        IntervalsStreamEntry[] | Record<string, unknown>
      >(url, credentials);

      const byType = new Map<string, RawStreamEntry>();
      if (Array.isArray(payload)) {
        for (const item of payload) {
          if (item.type && Array.isArray(item.data)) {
            byType.set(item.type, {
              data: item.data,
              data2: Array.isArray(item.data2) ? item.data2 : undefined,
            });
          }
        }
        return this.normalizeStreamMap(byType);
      }

      if (payload && typeof payload === 'object') {
        for (const [key, value] of Object.entries(payload)) {
          if (Array.isArray(value)) {
            byType.set(key, { data: value });
          } else if (
            value &&
            typeof value === 'object' &&
            Array.isArray((value as IntervalsStreamEntry).data)
          ) {
            const entry = value as IntervalsStreamEntry;
            byType.set(key, {
              data: entry.data!,
              data2: Array.isArray(entry.data2) ? entry.data2 : undefined,
            });
          }
        }
      }
      return this.normalizeStreamMap(byType);
    } catch (error) {
      this.logger.warn(
        `Stream activity ${activityId} gagal ditarik, lanjut tanpa stream detail: ${(error as Error).message}`,
      );
      return { time: [] };
    }
  }

  private async fetchLaps(
    activityId: string,
    credentials: ProviderCredentials,
  ): Promise<RawLap[]> {
    const url = `${this.baseUrl}/activity/${encodeURIComponent(activityId)}/intervals`;
    try {
      const payload = await this.requestJson<
        IntervalsIntervalEntry[] | { icu_intervals?: IntervalsIntervalEntry[] }
      >(url, credentials);

      const list = Array.isArray(payload)
        ? payload
        : payload.icu_intervals ?? [];

      return list.map((lap, index) => {
        const durationSec = Math.max(
          1,
          Math.round(lap.moving_time ?? lap.elapsed_time ?? 1),
        );
        const distanceM = Number(lap.distance ?? 0);
        const avgPaceSec =
          distanceM > 0
            ? Math.round(((durationSec / distanceM) * 1000) * 10) / 10
            : lap.average_speed && lap.average_speed > 0.2
              ? Math.round((1000 / lap.average_speed) * 10) / 10
              : null;

        return {
          lapIndex: index + 1,
          distanceM,
          durationSec,
          avgPaceSec,
          avgHr: lap.average_heartrate ? Math.round(lap.average_heartrate) : null,
          elevGainM: lap.total_elevation_gain ?? null,
          avgCadence: lap.average_cadence ? Math.round(lap.average_cadence) : null,
        };
      });
    } catch {
      return [];
    }
  }

  private isValidLatLng(lat: unknown, lng: unknown): boolean {
    if (typeof lat !== 'number' || typeof lng !== 'number') {
      return false;
    }
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
      return false;
    }
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      return false;
    }
    if (lat === 0 && lng === 0) {
      return false;
    }
    return true;
  }

  private normalizeStreamMap(byType: Map<string, RawStreamEntry>): RawStreams {
    const rawTime = (byType.get('time')?.data ?? []) as Array<number | null>;
    const latlngEntry = byType.get('latlng');
    const rawLat = latlngEntry?.data ?? [];
    const rawLng = latlngEntry?.data2;
    const len =
      rawTime.length > 0
        ? rawTime.length
        : Math.max(
            rawLat.length,
            rawLng?.length ?? 0,
            byType.get('altitude')?.data.length ?? 0,
            byType.get('velocity_smooth')?.data.length ?? 0,
            byType.get('heartrate')?.data.length ?? 0,
            byType.get('cadence')?.data.length ?? 0,
          );

    const time =
      rawTime.length > 0
        ? rawTime.map((val, idx) =>
            typeof val === 'number' && Number.isFinite(val)
              ? Math.round(val)
              : idx,
          )
        : Array.from({ length: len }, (_, idx) => idx);

    const latlng: Array<[number, number] | null> = new Array(len);
    if (Array.isArray(rawLng)) {
      // Format resmi Intervals.icu: lat di data[], lng di data2[]
      for (let i = 0; i < len; i += 1) {
        const lat = rawLat[i];
        const lng = rawLng[i];
        latlng[i] = this.isValidLatLng(lat, lng)
          ? [lat as number, lng as number]
          : null;
      }
    } else {
      // Fallback format pasangan: [[lat, lng], ...]
      for (let i = 0; i < len; i += 1) {
        const pair = rawLat[i];
        if (
          Array.isArray(pair) &&
          pair.length >= 2 &&
          this.isValidLatLng(pair[0], pair[1])
        ) {
          latlng[i] = [pair[0] as number, pair[1] as number];
        } else {
          latlng[i] = null;
        }
      }
    }

    const toNumArray = (key: string): Array<number | null> => {
      const arr = byType.get(key)?.data ?? [];
      return Array.from({ length: len }, (_, i) => {
        const val = arr[i];
        return typeof val === 'number' && Number.isFinite(val) ? val : null;
      });
    };

    return {
      time,
      latlng,
      altitude: toNumArray('altitude'),
      velocity: toNumArray('velocity_smooth'),
      heartrate: toNumArray('heartrate'),
      cadence: toNumArray('cadence'),
    };
  }

  private isStravaRestricted(item: IntervalsActivitySummary): boolean {
    const source = String(item.source ?? '').toUpperCase();
    if (source === 'STRAVA') {
      return true;
    }
    const note = String(item._note ?? '').toLowerCase();
    return note.includes('strava');
  }

  private async requestJson<T>(
    url: string,
    credentials: ProviderCredentials,
  ): Promise<T> {
    const response = await this.fetchWithRetry(url, {
      headers: {
        Authorization: this.buildAuthHeader(credentials),
        Accept: 'application/json',
      },
    });

    if (response.status === 401 || response.status === 403) {
      throw new UnauthorizedException(
        'Token atau API Key Intervals.icu ditolak (401/403).',
      );
    }
    if (!response.ok) {
      throw new Error(`Intervals.icu API error HTTP ${response.status} pada ${url}`);
    }
    return (await response.json()) as T;
  }

  private async fetchWithRetry(url: string, init: RequestInit): Promise<Response> {
    let attempt = 0;
    while (true) {
      const response = await this.fetchFn(url, init);
      const retryable = response.status === 429 || response.status >= 500;
      if (!retryable || attempt >= this.maxRetries) {
        return response;
      }

      const retryAfterHeader = response.headers.get('retry-after');
      const retryAfterMs =
        retryAfterHeader && !Number.isNaN(Number(retryAfterHeader))
          ? Number(retryAfterHeader) * 1000
          : this.retryDelayMs * 2 ** attempt;

      attempt += 1;
      await new Promise((resolve) => setTimeout(resolve, retryAfterMs));
    }
  }

  private toIntOrNull(value: number | null | undefined): number | null {
    return typeof value === 'number' && Number.isFinite(value)
      ? Math.round(value)
      : null;
  }

  private buildAuthHeader(credentials: ProviderCredentials): string {
    if (credentials.authMode === 'oauth2') {
      return `Bearer ${credentials.accessToken ?? ''}`;
    }
    const token = Buffer.from(`API_KEY:${credentials.apiKey ?? ''}`).toString(
      'base64',
    );
    return `Basic ${token}`;
  }

  private readHeader(
    headers: Record<string, string | string[] | undefined>,
    name: string,
  ): string | undefined {
    const key = Object.keys(headers).find((k) => k.toLowerCase() === name);
    if (!key) {
      return undefined;
    }
    const value = headers[key];
    return Array.isArray(value) ? value[0] : value;
  }

  private extractBearer(header?: string): string | undefined {
    if (!header?.startsWith('Bearer ')) {
      return undefined;
    }
    return header.slice('Bearer '.length).trim();
  }

  private async mapWithConcurrency<T, R>(
    items: T[],
    concurrency: number,
    mapper: (item: T) => Promise<R>,
  ): Promise<R[]> {
    const results: R[] = new Array(items.length);
    let nextIndex = 0;

    const workers = Array.from(
      { length: Math.min(concurrency, items.length) },
      async () => {
        while (nextIndex < items.length) {
          const current = nextIndex;
          nextIndex += 1;
          results[current] = await mapper(items[current]);
        }
      },
    );

    await Promise.all(workers);
    return results;
  }
}
