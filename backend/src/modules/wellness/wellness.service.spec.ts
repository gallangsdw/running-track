import { describe, expect, it } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  dailyWellness,
  pausePeriods,
  personalBests,
  plannedSessions,
  syncJobs,
  trainingBlocks,
  userIntegrations,
  userTrainingSettings,
} from '../../database/schema';
import { MetricsService } from '../metrics/metrics.service';
import { WellnessService } from './wellness.service';

function createWellnessMockDb(seed: {
  activities?: Array<Record<string, unknown>>;
  wellness?: Array<Record<string, unknown>>;
  pbs?: Array<Record<string, unknown>>;
  blocks?: Array<Record<string, unknown>>;
  planned?: Array<Record<string, unknown>>;
}) {
  const store = {
    activities: seed.activities ?? [],
    wellness: seed.wellness ?? [],
    pbs: seed.pbs ?? [],
    blocks: seed.blocks ?? [],
    planned: seed.planned ?? [],
    settings: [{ userId: 'u1', homeTilePrefs: { visibleTiles: ['readiness'] } }],
    integrations: [{ status: 'active', lastSyncAt: new Date() }],
    jobs: [{ id: 'job-1', status: 'done' }],
    pauses: [],
  };

  function rowsFor(table: unknown): Array<Record<string, unknown>> {
    if (table === activities) return store.activities;
    if (table === dailyWellness) return store.wellness;
    if (table === personalBests) return store.pbs;
    if (table === trainingBlocks) return store.blocks;
    if (table === plannedSessions) return store.planned;
    if (table === userTrainingSettings) return store.settings;
    if (table === userIntegrations) return store.integrations;
    if (table === syncJobs) return store.jobs;
    if (table === pausePeriods) return store.pauses;
    return [];
  }

  const makeSelectChain = () => {
    let targetTable: unknown = null;
    const chain = {
      from: (t: unknown) => {
        targetTable = t;
        return chain;
      },
      where: () => chain,
      orderBy: () => chain,
      limit: (n: number) => Promise.resolve(rowsFor(targetTable).slice(0, n)),
      then: (resolve: (val: unknown) => void) => resolve(rowsFor(targetTable)),
    };
    return chain;
  };

  return {
    db: { select: () => makeSelectChain() } as unknown as DatabaseService['db'],
  };
}

describe('WellnessService', () => {
  it('builds 1-shot Home summary in free and training modes', async () => {
    const now = new Date();
    const todayStr = now.toISOString().slice(0, 10);
    const twoHoursAgo = new Date(now.getTime() - 2 * 3_600_000);

    const { db } = createWellnessMockDb({
      activities: [
        {
          id: 'act-1',
          startedAt: twoHoursAgo,
          distanceM: 10000,
          elapsedSec: 3000,
          movingSec: 3000,
          avgPaceSec: 300,
          avgHr: 152,
          rtss: '70.00',
          hrtss: '68.00',
          hrDriftPct: '2.50',
          zoneSeconds: { z1: 300, z2: 1800, z3: 600, z4: 300, z5: 0 },
          impactAnalysis: { level: 'sedang', verdict: 'extra' },
          isEstimated: false,
          matchStatus: 'unlinked',
        },
      ],
      wellness: [
        {
          date: todayStr,
          sleepScore: 85,
          rhr: 50,
          dailyLoad: '70.00',
          ctl: '42.00',
          atl: '48.00',
          tsb: '-6.00',
          readinessScore: 78,
          readinessStatus: 'optimal',
        },
      ],
      pbs: [{ activityId: 'act-1', distanceBucket: '10k', elapsedSec: 3000 }],
    });

    const freeService = new WellnessService(
      { db } as unknown as DatabaseService,
      { resolveAppMode: async () => 'free' } as unknown as MetricsService,
    );

    const home = await freeService.getHomeSummary('u1');
    expect(home.appMode).toBe('free');
    expect(home.tiles.readiness.score).toBe(78);
    expect(home.tiles.sleepScore).toBe(85);
    expect(home.tiles.recoveryHours).toBeGreaterThan(20);
    expect(home.recentActivities).toHaveLength(1);
    expect(home.recentActivities[0].pbBadges).toEqual(['10k']);
    expect(home.modeTile.mode).toBe('free');
    expect(home.syncStatus.intervalsConnected).toBe(true);
  });

  it('computes performance overview (PMC, weekly volume, zones, aerobic EF) and canonical PBs', async () => {
    const today = new Date();
    const todayStr = today.toISOString().slice(0, 10);

    const { db } = createWellnessMockDb({
      wellness: [
        {
          date: todayStr,
          dailyLoad: '65.00',
          ctl: '44.00',
          atl: '52.00',
          tsb: '-8.00',
        },
      ],
      activities: [
        {
          id: 'act-aerobic',
          startedAt: today,
          distanceM: 8000,
          movingSec: 2700, // 45m >= 30m
          avgPaceSec: 337.5,
          avgHr: 142,
          rtss: '55.00',
          efficiencyFactor: '1.2500',
          zoneSeconds: { z1: 200, z2: 2000, z3: 500, z4: 0, z5: 0 },
          isEstimated: false,
        },
        {
          id: 'act-estimated',
          startedAt: today,
          distanceM: 5000,
          movingSec: 1500,
          avgPaceSec: 300,
          avgHr: null,
          rtss: '35.00',
          efficiencyFactor: null,
          zoneSeconds: { z1: 0, z2: 1500, z3: 0, z4: 0, z5: 0 },
          isEstimated: true,
        },
      ],
      pbs: [
        {
          distanceBucket: '5k',
          elapsedSec: 1200,
          achievedAt: today,
          activityId: 'act-aerobic',
        },
      ],
    });

    const service = new WellnessService(
      { db } as unknown as DatabaseService,
      { resolveAppMode: async () => 'free' } as unknown as MetricsService,
    );

    const overview = await service.getPerformanceOverview('u1', '4w');
    expect(overview.range).toBe('4w');
    expect(overview.current.formStatus).toBe('optimal');
    expect(overview.pmcSeries).toHaveLength(1);
    expect(overview.weeklyVolume).toHaveLength(1);
    expect(overview.weeklyVolume[0].distanceM).toBe(13000);
    expect(overview.efficiencyTrend).toHaveLength(1);
    expect(overview.efficiencyTrend[0].activityId).toBe('act-aerobic');

    const pbs = await service.getPersonalBests('u1');
    expect(pbs).toHaveLength(5);
    expect(pbs[0].distanceBucket).toBe('1k');
    expect(pbs[0].elapsedSec).toBeNull();
    expect(pbs[1].distanceBucket).toBe('5k');
    expect(pbs[1].elapsedSec).toBe(1200);
    expect(pbs[1].paceSecPerKm).toBe(240);
  });
});
