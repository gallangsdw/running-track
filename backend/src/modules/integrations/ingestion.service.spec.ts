import { describe, expect, it, vi } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import { activities, activityLaps } from '../../database/schema';
import { MetricsService } from '../metrics/metrics.service';
import { analyzeActivityMetrics } from '../metrics/engine/activity-metrics';
import { IngestionService } from './ingestion.service';
import { RawActivityPayload } from './providers/data-provider.interface';
import { StreamStorage } from './storage/stream-storage.interface';

function makePayload(overrides?: Partial<RawActivityPayload>): RawActivityPayload {
  return {
    externalId: 'ext-123',
    source: 'intervals_icu',
    title: 'Morning Run',
    startedAt: new Date('2026-12-01T06:00:00Z'),
    elapsedSec: 3,
    movingSec: 3,
    distanceM: 500,
    elevationGainM: 5,
    avgHr: 150,
    maxHr: 160,
    avgCadence: 175,
    sportType: 'Run',
    hasHeartRate: true,
    laps: [],
    streams: {
      time: [0, 1, 2],
      latlng: [
        [-6.2088, 106.8456],
        [-6.2089, 106.8457],
        [-6.209, 106.8458],
      ],
      altitude: [10, 10.5, 11],
      velocity: [3.2, 3.3, 3.4],
      heartrate: [148, 150, 152],
      cadence: [174, 175, 176],
    },
    ...overrides,
  };
}

function createMocks(existingRow: {
  id: string;
  streamR2Key: string | null;
  streamPreview: {
    sampleCount: number;
    timeSec: number[];
    paceSec: Array<number | null>;
    hr: Array<number | null>;
    altM: Array<number | null>;
    lat?: Array<number | null>;
    lng?: Array<number | null>;
  } | null;
  elapsedSec: number;
  movingSec: number;
  distanceM: number;
}) {
  const updateSetMock = vi.fn((_values: Record<string, unknown>) => ({
    where: vi.fn().mockResolvedValue(undefined),
  }));
  const updateMock = vi.fn(() => ({
    set: updateSetMock,
  }));

  const selectLimitMock = vi.fn().mockResolvedValue([existingRow]);
  const selectWhereMock = vi.fn(() => ({
    limit: selectLimitMock,
  }));
  const selectFromMock = vi.fn(() => ({
    where: selectWhereMock,
  }));
  const selectMock = vi.fn(() => ({
    from: selectFromMock,
  }));

  const db = {
    select: selectMock,
    update: updateMock,
  };

  const databaseService = { db } as unknown as DatabaseService;
  const streamStorage: StreamStorage = {
    putStream: vi.fn().mockResolvedValue(undefined),
    getStream: vi.fn().mockResolvedValue(null),
    deleteStream: vi.fn().mockResolvedValue(undefined),
  };
  const metricsService = {
    loadUserMetricsConfig: vi.fn().mockResolvedValue({
      zoneModel: 'hr_zones',
      thresholdPaceSec: null,
      lthr: null,
      hrMax: null,
      restingHr: null,
      vdot: null,
      targetRaceDistanceM: null,
      targetRaceTimeSec: null,
    }),
  } as unknown as MetricsService;

  return {
    service: new IngestionService(databaseService, streamStorage, metricsService),
    streamStorage,
    updateMock,
    updateSetMock,
  };
}

describe('IngestionService exact-duplicate GPS enrichment', () => {
  it('enriches streamR2Key and streamPreview when exact duplicate lacks valid GPS and incoming streams have GPS', async () => {
    const { service, streamStorage, updateSetMock } = createMocks({
      id: 'act-uuid-1',
      streamR2Key: 'streams/user-1/act-uuid-1.json.gz',
      streamPreview: {
        sampleCount: 3,
        timeSec: [0, 1, 2],
        paceSec: [312, 303, 294],
        hr: [148, 150, 152],
        altM: [10, 10.5, 11],
        lat: [null, null, null],
        lng: [null, null, null],
      },
      elapsedSec: 3,
      movingSec: 3,
      distanceM: 500,
    });

    const summary = await service.ingestActivities('user-1', [makePayload()]);

    expect(summary).toEqual({
      inserted: 0,
      enriched: 1,
      skippedDuplicates: 0,
    });
    expect(streamStorage.putStream).toHaveBeenCalledTimes(1);
    expect(streamStorage.putStream).toHaveBeenCalledWith(
      'streams/user-1/act-uuid-1.json.gz',
      expect.objectContaining({
        lat: [-6.2088, -6.2089, -6.209],
        lng: [106.8456, 106.8457, 106.8458],
      }),
    );

    expect(updateSetMock).toHaveBeenCalledTimes(1);
    const updatePayload = updateSetMock.mock.calls[0][0];
    expect(Object.keys(updatePayload).sort()).toEqual([
      'streamPreview',
      'streamR2Key',
      'updatedAt',
    ]);
    expect(updatePayload.streamR2Key).toBe('streams/user-1/act-uuid-1.json.gz');
    expect(updatePayload.streamPreview).toEqual(
      expect.objectContaining({
        lat: [-6.2088, -6.2089, -6.209],
        lng: [106.8456, 106.8457, 106.8458],
      }),
    );
  });

  it('skips exact duplicate without updating storage or DB when streamPreview already has valid GPS', async () => {
    const { service, streamStorage, updateMock } = createMocks({
      id: 'act-uuid-2',
      streamR2Key: 'streams/user-1/act-uuid-2.json.gz',
      streamPreview: {
        sampleCount: 2,
        timeSec: [0, 1],
        paceSec: [310, 305],
        hr: [148, 150],
        altM: [10, 10.5],
        lat: [-6.2088, -6.2089],
        lng: [106.8456, 106.8457],
      },
      elapsedSec: 2,
      movingSec: 2,
      distanceM: 400,
    });

    const summary = await service.ingestActivities('user-1', [makePayload()]);

    expect(summary).toEqual({
      inserted: 0,
      enriched: 0,
      skippedDuplicates: 1,
    });
    expect(streamStorage.putStream).not.toHaveBeenCalled();
    expect(updateMock).not.toHaveBeenCalled();
  });
});

function createInsertMocks() {
  const insertedLaps: Array<Record<string, unknown>> = [];
  let selectCall = 0;

  const selectMock = vi.fn(() => ({
    from: vi.fn(() => ({
      where: vi.fn(() => {
        selectCall += 1;
        if (selectCall === 1) {
          // Exact deduplication query returns .limit(1)
          return { limit: vi.fn().mockResolvedValue([]) };
        }
        // Fuzzy deduplication nearby query resolves directly
        return Promise.resolve([]);
      }),
    })),
  }));

  const txInsertMock = vi.fn((table: unknown) => ({
    values: vi.fn(async (rows: unknown) => {
      if (table === activityLaps && Array.isArray(rows)) {
        insertedLaps.push(...(rows as Array<Record<string, unknown>>));
      }
      return undefined;
    }),
  }));

  const db = {
    select: selectMock,
    transaction: vi.fn(async (cb: (tx: { insert: typeof txInsertMock }) => Promise<void>) =>
      cb({ insert: txInsertMock }),
    ),
  };

  const userConfig = {
    zoneModel: 'hr_zones' as const,
    thresholdPaceSec: null,
    lthr: null,
    hrMax: null,
    restingHr: null,
    vdot: null,
    targetRaceDistanceM: null,
    targetRaceTimeSec: null,
  };

  const metricsService = {
    loadUserMetricsConfig: vi.fn().mockResolvedValue(userConfig),
    analyzeAndPrepareActivity: vi.fn(
      async (_userId: string, payload: RawActivityPayload) =>
        analyzeActivityMetrics(payload, userConfig),
    ),
    upsertDetectedPbs: vi.fn().mockResolvedValue(undefined),
    recomputeUserDailyWellnessAndImpacts: vi.fn().mockResolvedValue(undefined),
  } as unknown as MetricsService;

  const streamStorage: StreamStorage = {
    putStream: vi.fn().mockResolvedValue(undefined),
    getStream: vi.fn().mockResolvedValue(null),
    deleteStream: vi.fn().mockResolvedValue(undefined),
  };

  return {
    service: new IngestionService(
      { db } as unknown as DatabaseService,
      streamStorage,
      metricsService,
    ),
    insertedLaps,
    activitiesTable: activities,
  };
}

function makeMultiKmPayload(laps: RawActivityPayload['laps']): RawActivityPayload {
  // 2500m over 750s (~5:00/km)
  const totalSec = 750;
  const n = totalSec + 1;
  const speed = 2500 / totalSec;
  return makePayload({
    externalId: 'multi-km-1',
    elapsedSec: totalSec,
    movingSec: totalSec,
    distanceM: 2500,
    laps,
    streams: {
      time: Array.from({ length: n }, (_, i) => i),
      altitude: Array.from({ length: n }, () => 10),
      velocity: Array.from({ length: n }, () => speed),
      heartrate: Array.from({ length: n }, () => 150),
      cadence: Array.from({ length: n }, () => 174),
    },
  });
}

describe('IngestionService 1 km splits fallback', () => {
  it('generates 1 km splits when incoming payload has <= 1 lap and distance > 1200m', async () => {
    const { service, insertedLaps } = createInsertMocks();

    const summary = await service.ingestActivities('user-1', [
      makeMultiKmPayload([
        {
          lapIndex: 1,
          distanceM: 2500,
          durationSec: 750,
          avgPaceSec: 300,
          avgHr: 150,
        },
      ]),
    ]);

    expect(summary).toEqual({
      inserted: 1,
      enriched: 0,
      skippedDuplicates: 0,
    });
    expect(insertedLaps).toHaveLength(3);
    expect(insertedLaps.map((l) => l.lapIndex)).toEqual([1, 2, 3]);
    expect(insertedLaps.map((l) => l.distanceM)).toEqual([1000, 1000, 500]);
  });

  it('preserves source laps when incoming payload already has 2+ laps', async () => {
    const { service, insertedLaps } = createInsertMocks();

    const summary = await service.ingestActivities('user-1', [
      makeMultiKmPayload([
        {
          lapIndex: 1,
          distanceM: 1200,
          durationSec: 360,
          avgPaceSec: 300,
          avgHr: 148,
        },
        {
          lapIndex: 2,
          distanceM: 1300,
          durationSec: 390,
          avgPaceSec: 300,
          avgHr: 154,
        },
      ]),
    ]);

    expect(summary).toEqual({
      inserted: 1,
      enriched: 0,
      skippedDuplicates: 0,
    });
    expect(insertedLaps).toHaveLength(2);
    expect(insertedLaps.map((l) => l.distanceM)).toEqual([1200, 1300]);
  });
});
