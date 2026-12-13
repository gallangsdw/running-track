import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { BadRequestException, NotFoundException } from '@nestjs/common';
import { afterEach, describe, expect, it } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  activityGears,
  activityLaps,
  gears,
  personalBests,
  plannedSessions,
  trainingBlocks,
} from '../../database/schema';
import { LocalStreamStorage } from '../integrations/storage/local-stream.storage';
import { MetricsService } from '../metrics/metrics.service';
import { ActivitiesService } from './activities.service';

const ACT_ID = '550e8400-e29b-41d4-a716-446655440001';
const GEAR_1 = '550e8400-e29b-41d4-a716-446655440010';
const GEAR_2 = '550e8400-e29b-41d4-a716-446655440011';

function createActivitiesMockDb(seed: {
  activities: Array<Record<string, unknown>>;
  laps?: Array<Record<string, unknown>>;
  pbs?: Array<Record<string, unknown>>;
  gears?: Array<Record<string, unknown>>;
  activityGears?: Array<{ activityId: string; gearId: string }>;
  blocks?: Array<Record<string, unknown>>;
  plannedSessions?: Array<Record<string, unknown>>;
}) {
  const store = {
    activities: seed.activities,
    laps: seed.laps ?? [],
    pbs: seed.pbs ?? [],
    gears: seed.gears ?? [],
    activityGears: seed.activityGears ?? [],
    blocks: seed.blocks ?? [],
    plannedSessions: seed.plannedSessions ?? [],
  };

  function rowsFor(table: unknown): Array<Record<string, unknown>> {
    if (table === activities) return store.activities;
    if (table === activityLaps) return store.laps;
    if (table === personalBests) return store.pbs;
    if (table === gears) return store.gears;
    if (table === activityGears) return store.activityGears as unknown as Array<Record<string, unknown>>;
    if (table === trainingBlocks) return store.blocks;
    if (table === plannedSessions) return store.plannedSessions;
    return [];
  }

  const extractStrings = (node: unknown, seen = new Set<unknown>()): string[] => {
    if (!node || typeof node !== 'object' || seen.has(node)) return [];
    seen.add(node);
    const out: string[] = [];
    if ('value' in node) {
      const val = (node as { value: unknown }).value;
      if (typeof val === 'string') out.push(val);
      else if (Array.isArray(val)) {
        for (const item of val) {
          if (typeof item === 'string') out.push(item);
        }
      }
    }
    for (const child of Object.values(node as Record<string, unknown>)) {
      if (Array.isArray(child)) {
        for (const item of child) out.push(...extractStrings(item, seen));
      } else if (child && typeof child === 'object') {
        out.push(...extractStrings(child, seen));
      }
    }
    return out;
  };

  const makeSelectChain = () => {
    let targetTable: unknown = null;
    let joinedGear = false;
    let limitNum: number | null = null;
    let offsetNum = 0;
    let whereStrings: string[] = [];

    const chain = {
      from: (t: unknown) => {
        targetTable = t;
        return chain;
      },
      innerJoin: () => {
        joinedGear = true;
        return chain;
      },
      where: (expr: unknown) => {
        whereStrings = extractStrings(expr);
        return chain;
      },
      orderBy: () => chain,
      limit: (n: number) => {
        limitNum = n;
        return chain;
      },
      offset: (n: number) => {
        offsetNum = n;
        return chain;
      },
      then: (resolve: (val: unknown) => void) => resolve(resolveRows()),
    };

    const resolveRows = () => {
      let rows: Array<Record<string, unknown>>;
      if (joinedGear && targetTable === activityGears) {
        rows = store.activityGears
          .map((link) => store.gears.find((g) => g.id === link.gearId))
          .filter((g): g is Record<string, unknown> => Boolean(g));
      } else if (targetTable === gears) {
        const uuidFilters = whereStrings.filter((s) => s.includes('-'));
        rows =
          uuidFilters.length > 0
            ? store.gears.filter((g) => uuidFilters.includes(String(g.id)))
            : rowsFor(targetTable);
      } else {
        rows = rowsFor(targetTable);
      }
      const sliced = offsetNum > 0 ? rows.slice(offsetNum) : rows;
      return limitNum !== null ? sliced.slice(0, limitNum) : sliced;
    };

    return chain;
  };

  const makeTxOrDb = () => ({
    select: () => makeSelectChain(),
    insert: (table: unknown) => ({
      values: (vals: Record<string, unknown> | Array<Record<string, unknown>>) => {
        const arr = Array.isArray(vals) ? vals : [vals];
        if (table === activityGears) {
          for (const item of arr) {
            store.activityGears.push(item as { activityId: string; gearId: string });
          }
        }
        return Promise.resolve();
      },
    }),
    delete: (table: unknown) => ({
      where: () => {
        if (table === activityGears) {
          store.activityGears.length = 0;
        }
        return Promise.resolve();
      },
    }),
    update: (table: unknown) => ({
      set: (patch: Record<string, unknown>) => ({
        where: (expr: unknown) => {
          if (table === activities && store.activities.length > 0) {
            if ('notes' in patch) {
              store.activities[0].notes = patch.notes;
            }
            if ('title' in patch) {
              store.activities[0].title = patch.title;
            }
          } else if (table === gears) {
            const targetIds = extractStrings(expr).filter((s) => s.includes('-'));
            const isSubtract = extractStrings(patch.totalDistanceM)
              .join(' ')
              .includes('GREATEST');
            for (const g of store.gears) {
              if (targetIds.includes(String(g.id))) {
                const cur = Number(g.totalDistanceM ?? 0);
                g.totalDistanceM = isSubtract
                  ? Math.max(0, cur - 10000)
                  : cur + 10000;
              }
            }
          }
          return Promise.resolve();
        },
      }),
    }),
    transaction: async (fn: (tx: unknown) => Promise<unknown>) => fn(makeTxOrDb()),
  });

  return { db: makeTxOrDb(), store };
}

describe('ActivitiesService', () => {
  const tempDirs: string[] = [];

  afterEach(() => {
    for (const dir of tempDirs) {
      rmSync(dir, { recursive: true, force: true });
    }
    tempDirs.length = 0;
  });

  it('rejects invalid UUID and throws NotFoundException when activity is missing', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'rt-act-'));
    tempDirs.push(dir);
    const { db } = createActivitiesMockDb({ activities: [] });
    const service = new ActivitiesService(
      { db } as unknown as DatabaseService,
      new LocalStreamStorage(dir),
      {
        loadUserMetricsConfig: async () => ({
          zoneModel: 'threshold_pace',
          thresholdPaceSec: 300,
        }),
      } as unknown as MetricsService,
    );

    await expect(service.getActivityDetail('u1', 'not-a-uuid')).rejects.toThrow(
      BadRequestException,
    );
    await expect(service.getActivityDetail('u1', ACT_ID)).rejects.toThrow(
      NotFoundException,
    );
  });

  it('returns activity detail, mobile/full streams, and updates notes & gears', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'rt-act-'));
    tempDirs.push(dir);
    const storage = new LocalStreamStorage(dir);
    const streamKey = `streams/u1/${ACT_ID}.json.gz`;

    await storage.putStream(streamKey, {
      v: 1,
      sampleRateHz: 1,
      time: [0, 1, 2],
      lat: [-6.2, -6.2001, -6.2002],
      lng: [106.8, 106.8001, 106.8002],
      alt: [10, 10.5, 11],
      paceSec: [300, 298, 295],
      hr: [145, 147, 148],
      cadence: [174, 174, 175],
    });

    const { db, store } = createActivitiesMockDb({
      activities: [
        {
          id: ACT_ID,
          userId: 'u1',
          externalSource: 'intervals_icu',
          externalId: 'i1',
          startedAt: new Date('2026-11-28T06:00:00Z'),
          distanceM: 10000,
          elapsedSec: 3000,
          movingSec: 3000,
          avgPaceSec: 300,
          gapSec: 298,
          ngpSec: 295,
          avgHr: 150,
          maxHr: 168,
          elevGainM: 45,
          avgCadence: 174,
          rtss: '72.50',
          hrtss: '70.10',
          hrDriftPct: '2.40',
          efficiencyFactor: '1.3500',
          zoneSeconds: { z1: 300, z2: 1800, z3: 600, z4: 300, z5: 0 },
          impactAnalysis: { level: 'sedang', verdict: 'extra' },
          streamR2Key: streamKey,
          streamPreview: {
            sampleCount: 3,
            timeSec: [0, 1, 2],
            paceSec: [300, 298, 295],
            hr: [145, 147, 148],
            altM: [10, 10.5, 11],
          },
          isEstimated: false,
          matchStatus: 'unlinked',
          plannedSessionId: null,
          notes: null,
          createdAt: new Date(),
          updatedAt: new Date(),
        },
      ],
      laps: [{ lapIndex: 1, distanceM: 1000, durationSec: 300 }],
      pbs: [{ distanceBucket: '10k', elapsedSec: 3000 }],
      gears: [
        { id: GEAR_1, type: 'shoe', name: 'Pegasus 41', brand: 'Nike', totalDistanceM: 10000, maxDistanceM: 700000 },
        { id: GEAR_2, type: 'shoe', name: 'Superblast 2', brand: 'ASICS', totalDistanceM: 0, maxDistanceM: 800000 },
      ],
      activityGears: [{ activityId: ACT_ID, gearId: GEAR_1 }],
      blocks: [{ id: 'blk-1', userId: 'u1', status: 'active' }],
      plannedSessions: [
        {
          id: 'ps-next',
          blockId: 'blk-1',
          scheduledDate: '2026-12-07',
          title: 'Threshold 8 km',
          sessionType: 'threshold',
          targetDistanceM: 8000,
          targetDurationSec: 2400,
          status: 'scheduled',
        },
      ],
    });

    const service = new ActivitiesService(
      { db } as unknown as DatabaseService,
      storage,
      {
        loadUserMetricsConfig: async () => ({
          zoneModel: 'hr_zones',
          lthr: 170,
          thresholdPaceSec: 300,
        }),
        resolveAppMode: async () => 'training',
      } as unknown as MetricsService,
    );

    const detail = await service.getActivityDetail('u1', ACT_ID);
    expect(detail.rtss).toBe(72.5);
    expect(detail.intensityFactor).toBe(1.02);
    expect(detail.runTypeLabel).toBe('Easy');
    expect(detail.title).toBe('10K');
    expect(detail.zoneBoundaries.model).toBe('hr_zones');
    expect(detail.zoneBoundaries.hrMethod).toBe('friel_lthr');
    expect(detail.zoneBoundaries.lthr).toBe(170);
    expect(detail.zoneBoundaries.thresholdPaceSec).toBe(300);
    expect(detail.zoneBoundaries.hrZones).toHaveLength(7);
    expect(detail.zoneBoundaries.hrZones.map((z) => z.zone)).toEqual([
      'z1',
      'z2',
      'z3',
      'z4',
      'z5a',
      'z5b',
      'z5c',
    ]);
    expect(detail.zoneBoundaries.hrZones.map((z) => z.label)).toEqual([
      'Pemulihan',
      'Aerobik',
      'Tempo',
      'Sub-Threshold',
      'Super-Threshold',
      'VO2 Max',
      'Anaerobik',
    ]);
    expect(typeof detail.zoneBoundaries.hrZones[0].minHr).toBe('number');
    expect(typeof detail.zoneBoundaries.hrZones[0].maxHr).toBe('number');
    expect(typeof detail.zoneBoundaries.hrZones[5].maxHr).toBe('number');
    expect(detail.zoneBoundaries.hrZones[6].maxHr).toBeNull();
    expect(detail.zoneBoundaries.paceZones).toHaveLength(5);
    expect(detail.zoneBoundaries.paceZones.map((z) => z.label)).toEqual([
      'Pemulihan',
      'Aerobik',
      'Tempo',
      'Threshold',
      'VO2 Max',
    ]);
    expect(detail.zoneBoundaries.paceZones[0].minPaceSecPerKm).toBeGreaterThan(
      300,
    );
    expect(detail.zoneBoundaries.paceZones[0].maxPaceSecPerKm).toBeNull();
    expect(
      detail.zoneBoundaries.paceZones[1].minPaceSecPerKm,
    ).toBeLessThanOrEqual(
      detail.zoneBoundaries.paceZones[1].maxPaceSecPerKm as number,
    );
    expect(detail.zoneBoundaries.paceZones[4].minPaceSecPerKm).toBeNull();
    expect(detail.zoneBoundaries.paceZones[4].maxPaceSecPerKm).toBeLessThan(
      300,
    );
    expect(detail.nextPlannedSession?.id).toBe('ps-next');
    expect(detail.pbBadges).toEqual(['10k']);
    expect(detail.laps).toHaveLength(1);
    expect(detail.gears).toHaveLength(1);

    const list = await service.listActivities('u1', { limit: 10, offset: 0 });
    expect(list.items[0].title).toBe('10K');
    expect(list.items[0].runTypeLabel).toBe('Easy');

    const mobileStream = await service.getActivityStreams('u1', ACT_ID, 'mobile');
    expect(mobileStream.resolution).toBe('mobile');
    expect((mobileStream.stream as { sampleCount: number }).sampleCount).toBe(3);

    const fullStream = await service.getActivityStreams('u1', ACT_ID, 'full');
    expect(fullStream.resolution).toBe('full');
    expect((fullStream.stream as { time: number[] }).time).toEqual([0, 1, 2]);

    const updated = await service.updateActivity('u1', ACT_ID, {
      title: 'Teman Pagi di GBK',
      notes: 'Pagi sejuk di GBK',
      gearIds: [GEAR_2],
    });
    expect(updated.title).toBe('Teman Pagi di GBK');
    expect(updated.notes).toBe('Pagi sejuk di GBK');
    expect(store.activityGears).toEqual([{ activityId: ACT_ID, gearId: GEAR_2 }]);
    expect(store.gears[0].totalDistanceM).toBe(0);
    expect(store.gears[1].totalDistanceM).toBe(10000);
  });
});
