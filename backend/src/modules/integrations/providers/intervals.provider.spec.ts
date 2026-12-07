import { describe, expect, it, vi } from 'vitest';
import {
  IntervalsProvider,
  STRAVA_WARNING_MESSAGE,
} from './intervals.provider';

function jsonResponse(body: unknown, status = 200, headers?: Record<string, string>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json', ...headers },
  });
}

describe('IntervalsProvider', () => {
  it('validates credentials and fetches running activities while flagging Strava entries', async () => {
    const fetchMock = vi.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.endsWith('/athlete/i123')) {
        return jsonResponse({ id: 'i123', name: 'Gallang' });
      }
      if (url.includes('/athlete/i123/activities')) {
        return jsonResponse([
          {
            id: 'strava-999',
            type: 'Run',
            source: 'STRAVA',
            start_date: '2026-11-28T06:00:00Z',
            distance: 5000,
          },
          {
            id: 'ride-100',
            type: 'Ride',
            source: 'HUAWEI_HEALTH',
            start_date: '2026-11-28T07:00:00Z',
            distance: 20000,
          },
          {
            id: 'act-fit4-1',
            type: 'Run',
            source: 'HUAWEI_HEALTH',
            start_date: '2026-11-29T05:30:00Z',
            distance: 10020,
            elapsed_time: 3120,
            moving_time: 3100,
            total_elevation_gain: 48,
            average_heartrate: 152.6,
            max_heartrate: 174,
            average_cadence: 74.53086,
          },
        ]);
      }
      if (url.includes('/activity/act-fit4-1/streams.json')) {
        return jsonResponse([
          { type: 'time', data: [0, 1, 2] },
          {
            type: 'latlng',
            data: [
              [-6.2, 106.8],
              [-6.2001, 106.8001],
              [-6.2002, 106.8002],
            ],
          },
          { type: 'altitude', data: [12, 12.2, 12.4] },
          { type: 'velocity_smooth', data: [3.2, 3.3, 3.4] },
          { type: 'heartrate', data: [140, 142, 145] },
          { type: 'cadence', data: [172, 174, 176] },
        ]);
      }
      if (url.includes('/activity/act-fit4-1/intervals')) {
        return jsonResponse([
          {
            distance: 1000,
            elapsed_time: 310,
            moving_time: 310,
            average_heartrate: 148,
          },
        ]);
      }
      if (url.includes('/athlete/i123/wellness')) {
        return jsonResponse([
          {
            id: '2026-11-29',
            restingHR: 48,
            sleepSecs: 26400,
            sleepScore: 84,
            vo2max: 52,
          },
        ]);
      }
      return jsonResponse({}, 404);
    });

    const provider = new IntervalsProvider(undefined, {
      baseUrl: 'https://intervals.icu/api/v1',
      fetchFn: fetchMock as unknown as typeof fetch,
      retryDelayMs: 1,
    });

    const verified = await provider.validateCredentials('i123', 'secret-key');
    expect(verified).toEqual({ athleteId: 'i123', name: 'Gallang' });

    const creds = {
      athleteId: 'i123',
      authMode: 'api_key' as const,
      apiKey: 'secret-key',
    };

    const result = await provider.fetchActivities(creds, {
      oldest: '2026-11-28',
      newest: '2026-11-29',
    });

    expect(result.stravaRestrictedCount).toBe(1);
    expect(result.warnings).toContain(STRAVA_WARNING_MESSAGE);
    expect(result.activities).toHaveLength(1);
    expect(result.activities[0].externalId).toBe('act-fit4-1');
    expect(result.activities[0].avgHr).toBe(153);
    expect(result.activities[0].avgCadence).toBe(75);
    expect(result.activities[0].laps).toHaveLength(1);
    expect(result.activities[0].streams.heartrate).toEqual([140, 142, 145]);

    const wellness = await provider.fetchWellness(creds, {
      oldest: '2026-11-29',
      newest: '2026-11-29',
    });
    expect(wellness).toEqual([
      {
        date: '2026-11-29',
        rhr: 48,
        sleepSec: 26400,
        sleepScore: 84,
        vo2max: 52,
        hrvRmssd: null,
      },
    ]);
  });

  it('retries on HTTP 429 rate-limit and verifies webhook secrets safely', async () => {
    let calls = 0;
    const fetchMock = vi.fn(async () => {
      calls += 1;
      if (calls === 1) {
        return new Response('rate limited', { status: 429 });
      }
      return jsonResponse({ id: 'i123', name: 'Runner' });
    });

    const provider = new IntervalsProvider(undefined, {
      fetchFn: fetchMock as unknown as typeof fetch,
      retryDelayMs: 1,
    });

    const verified = await provider.validateCredentials('i123', 'api-key');
    expect(verified.athleteId).toBe('i123');
    expect(calls).toBe(2);

    expect(
      provider.verifyWebhook({ 'x-intervals-secret': 'top-secret' }, 'top-secret'),
    ).toBe(true);
    expect(
      provider.verifyWebhook({ 'x-intervals-secret': 'wrong-secret' }, 'top-secret'),
    ).toBe(false);
  });

  it('parses Intervals.icu native latlng format (data + data2) and filters invalid GPS coordinates', async () => {
    const fetchMock = vi.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.includes('/athlete/i123/activities')) {
        return jsonResponse([
          {
            id: 'act-native-gps',
            type: 'Run',
            source: 'HUAWEI_HEALTH',
            start_date: '2026-12-01T06:00:00Z',
            distance: 3000,
            elapsed_time: 900,
            moving_time: 900,
          },
        ]);
      }
      if (url.includes('/activity/act-native-gps/streams.json')) {
        return jsonResponse([
          { type: 'time', data: [0, 1, 2, 3, 4, 5] },
          {
            type: 'latlng',
            data: [-6.2088, null, 0, 95, -6.209, -6.2089],
            data2: [106.8456, 106.8457, 0, 106.8458, 185, 106.8457],
          },
          { type: 'heartrate', data: [140, 142, 144, 145, 146, 147] },
        ]);
      }
      if (url.includes('/activity/act-native-gps/intervals')) {
        return jsonResponse([]);
      }
      return jsonResponse({}, 404);
    });

    const provider = new IntervalsProvider(undefined, {
      baseUrl: 'https://intervals.icu/api/v1',
      fetchFn: fetchMock as unknown as typeof fetch,
      retryDelayMs: 1,
    });

    const result = await provider.fetchActivities(
      { athleteId: 'i123', authMode: 'api_key', apiKey: 'secret-key' },
      { oldest: '2026-12-01', newest: '2026-12-01' },
    );

    expect(result.activities).toHaveLength(1);
    expect(result.activities[0].streams.latlng).toEqual([
      [-6.2088, 106.8456],
      null,
      null,
      null,
      null,
      [-6.2089, 106.8457],
    ]);
  });

  it('handles streams without time array safely when latlng data + data2 is present', async () => {
    const fetchMock = vi.fn(async () =>
      jsonResponse([
        {
          type: 'latlng',
          data: [-6.2088, -6.2089],
          data2: [106.8456, 106.8457],
        },
      ]),
    );

    const provider = new IntervalsProvider(undefined, {
      baseUrl: 'https://intervals.icu/api/v1',
      fetchFn: fetchMock as unknown as typeof fetch,
      retryDelayMs: 1,
    });

    const streams = await provider.fetchStreams('act-no-time', {
      athleteId: 'i123',
      authMode: 'api_key',
      apiKey: 'secret-key',
    });

    expect(streams.time).toEqual([0, 1]);
    expect(streams.latlng).toEqual([
      [-6.2088, 106.8456],
      [-6.2089, 106.8457],
    ]);
  });
});
