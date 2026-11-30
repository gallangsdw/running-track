import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  dailyWellness,
  pausePeriods,
  personalBests,
  plannedSessions,
  syncJobs,
  trainingBlocks,
  userTrainingSettings,
} from '../../database/schema';
import { ImpactService } from '../impact/impact.service';
import { LocalStreamStorage } from '../integrations/storage/local-stream.storage';
import { MetricsService } from './metrics.service';

function createMockDb(seed?: {
  settings?: Array<Record<string, unknown>>;
  wellness?: Array<Record<string, unknown>>;
  activities?: Array<Record<string, unknown>>;
  pbs?: Array<Record<string, unknown>>;
  pauses?: Array<Record<string, unknown>>;
  blocks?: Array<Record<string, unknown>>;
  planned?: Array<Record<string, unknown>>;
  jobs?: Array<Record<string, unknown>>;
}) {
  const store = {
    settings: seed?.settings ?? [],
    wellness: seed?.wellness ?? [],
    activities: seed?.activities ?? [],
    pbs: seed?.pbs ?? [],
    pauses: seed?.pauses ?? [],
    blocks: seed?.blocks ?? [],
    planned: seed?.planned ?? [],
    jobs: seed?.jobs ?? [],
  };

  function tableRows(table: unknown): Array<Record<string, unknown>> {
    if (table === userTrainingSettings) return store.settings;
    if (table === dailyWellness) return store.wellness;
    if (table === activities) return store.activities;
    if (table === personalBests) return store.pbs;
    if (table === pausePeriods) return store.pauses;
    if (table === trainingBlocks) return store.blocks;
    if (table === plannedSessions) return store.planned;
    if (table === syncJobs) return store.jobs;
    return [];
  }

  const db = {
    select: () => {
      let targetTable: unknown = null;
      let limitVal: number | null = null;
      const chain = {
        from: (t: unknown) => {
          targetTable = t;
          return chain;
        },
        where: () => chain,
        orderBy: () => chain,
        limit: (n: number) => {
          limitVal = n;
          const rows = tableRows(targetTable);
          return Promise.resolve(rows.slice(0, limitVal));
        },
        then: (resolve: (val: unknown) => void) => {
          const rows = tableRows(targetTable);
          resolve(limitVal !== null ? rows.slice(0, limitVal) : rows);
        },
      };
      return chain;
    },
    insert: (table: unknown) => ({
      values: (vals: Record<string, unknown> | Array<Record<string, unknown>>) => {
        const arr = Array.isArray(vals) ? vals : [vals];
        const rows = tableRows(table);
        const execInsert = () => {
          for (const item of arr) {
            if (table === dailyWellness) {
              const idx = rows.findIndex((r) => r.date === item.date);
              if (idx >= 0) {
                rows[idx] = { ...rows[idx], ...item };
                continue;
              }
            }
            rows.push({ id: `id-${rows.length + 1}`, ...item });
          }
          return Promise.resolve();
        };
        return {
          onConflictDoNothing: () => execInsert(),
          onConflictDoUpdate: () => execInsert(),
          then: (resolve: () => void) => execInsert().then(resolve),
        };
      },
    }),
    update: (table: unknown) => ({
      set: (patch: Record<string, unknown>) => ({
        where: () => {
          const rows = tableRows(table);
          if (table === syncJobs && rows.length > 0) {
            Object.assign(rows[0], patch);
          } else if (table === activities && rows.length > 0) {
            // Update first matching or all for simple mock
            for (const r of rows) {
              Object.assign(r, patch);
            }
          } else if (table === personalBests && rows.length > 0) {
            Object.assign(rows[0], patch);
          }
          return Promise.resolve();
        },
      }),
    }),
    delete: (table: unknown) => ({
      where: () => {
        const rows = tableRows(table);
        rows.length = 0;
        return Promise.resolve();
      },
    }),
  };

  return { db, store };
}

describe('MetricsService', () => {
  const tempDirs: string[] = [];

  afterEach(() => {
    for (const dir of tempDirs) {
      rmSync(dir, { recursive: true, force: true });
    }
    tempDirs.length = 0;
  });

  it('loads user config with 14-day median RHR and resolves app mode', async () => {
    const { db } = createMockDb({
      settings: [
        {
          userId: 'u1',
          zoneModel: 'daniels_vdot',
          thresholdPaceSec: 270,
          lthr: 172,
          hrMax: 194,
          vdot: '48.50',
        },
      ],
      wellness: [{ rhr: 50 }, { rhr: 52 }, { rhr: 54 }],
      blocks: [{ status: 'active' }],
    });

    const dir = mkdtempSync(join(tmpdir(), 'rt-metrics-'));
    tempDirs.push(dir);
    const service = new MetricsService(
      { db } as unknown as DatabaseService,
      new ImpactService(),
      new LocalStreamStorage(dir),
    );

    const cfg = await service.loadUserMetricsConfig('u1');
    expect(cfg.zoneModel).toBe('daniels_vdot');
    expect(cfg.vdot).toBe(48.5);
    expect(cfg.restingHr).toBe(52);

    const mode = await service.resolveAppMode('u1');
    expect(mode).toBe('training');
  });

  it('resolves jeda and recovery modes with priority over active block', async () => {
    const { db, store } = createMockDb({
      pauses: [{ id: 'p1', endedAt: null }],
      blocks: [{ status: 'active' }],
    });
    const dir = mkdtempSync(join(tmpdir(), 'rt-metrics-'));
    tempDirs.push(dir);
    const service = new MetricsService(
      { db } as unknown as DatabaseService,
      new ImpactService(),
      new LocalStreamStorage(dir),
    );

    expect(await service.resolveAppMode('u1')).toBe('jeda');
    store.pauses.length = 0;
    store.blocks[0].status = 'recovery';
    expect(await service.resolveAppMode('u1')).toBe('recovery');
  });

  it('recomputes daily wellness PMC/readiness, updates activity impacts, and runs recalculation job', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'rt-metrics-'));
    tempDirs.push(dir);
    const storage = new LocalStreamStorage(dir);
    const streamKey = 'streams/u1/act-1.json.gz';

    const time = Array.from({ length: 1800 }, (_, i) => i);
    await storage.putStream(streamKey, {
      v: 1,
      sampleRateHz: 1,
      time,
      lat: time.map(() => -6.2),
      lng: time.map(() => 106.8),
      alt: time.map(() => 12),
      paceSec: time.map(() => 300),
      hr: time.map(() => 155),
      cadence: time.map(() => 172),
    });

    const today = new Date();
    const { db, store } = createMockDb({
      settings: [
        {
          userId: 'u1',
          zoneModel: 'threshold_pace',
          thresholdPaceSec: 270,
          lthr: 170,
          hrMax: 190,
        },
      ],
      activities: [
        {
          id: 'act-1',
          userId: 'u1',
          externalSource: 'intervals_icu',
          externalId: 'i1',
          startedAt: today,
          distanceM: 6000,
          elapsedSec: 1800,
          movingSec: 1800,
          avgHr: 155,
          maxHr: 165,
          elevGainM: 0,
          avgCadence: 172,
          rtss: '42.00',
          hrtss: '40.00',
          hrDriftPct: null,
          zoneSeconds: { z1: 0, z2: 1800, z3: 0, z4: 0, z5: 0 },
          isEstimated: false,
          matchStatus: 'unlinked',
          plannedSessionId: null,
          streamR2Key: streamKey,
          streamPreview: null,
          impactAnalysis: null,
        },
      ],
      wellness: [
        {
          userId: 'u1',
          date: today.toISOString().slice(0, 10),
          sleepScore: 84,
          rhr: 52,
        },
      ],
      jobs: [{ id: 'job-1', userId: 'u1', type: 'recalculate', status: 'queued' }],
    });

    const service = new MetricsService(
      { db } as unknown as DatabaseService,
      new ImpactService(),
      storage,
    );

    const upsertSpy = vi.spyOn(service, 'upsertDetectedPbs');
    await service.runRecalculationJob('u1', 'job-1');

    expect(upsertSpy).toHaveBeenCalled();
    expect(store.jobs[0].status).toBe('done');
    expect(store.activities[0].impactAnalysis).toBeTruthy();
    expect(store.wellness.length).toBeGreaterThanOrEqual(1);
    expect(store.wellness[0].readinessScore).toBeGreaterThan(0);
    expect(store.pbs.length).toBeGreaterThanOrEqual(2); // 1k & 5k detected from 6km stream
  });
});
