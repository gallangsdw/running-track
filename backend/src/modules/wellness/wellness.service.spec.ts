import { describe, expect, it } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  activityLaps,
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
  laps?: Array<Record<string, unknown>>;
  wellness?: Array<Record<string, unknown>>;
  pbs?: Array<Record<string, unknown>>;
  blocks?: Array<Record<string, unknown>>;
  planned?: Array<Record<string, unknown>>;
  settings?: Array<Record<string, unknown>>;
}) {
  const store = {
    activities: seed.activities ?? [],
    laps: seed.laps ?? [],
    wellness: seed.wellness ?? [],
    pbs: seed.pbs ?? [],
    blocks: seed.blocks ?? [],
    planned: seed.planned ?? [],
    settings: seed.settings ?? [
      {
        userId: 'u1',
        zoneModel: 'threshold_pace',
        thresholdPaceSec: 300,
        homeTilePrefs: { visibleTiles: ['readiness'] },
      },
    ],
    integrations: [{ status: 'active', lastSyncAt: new Date() }],
    jobs: [{ id: 'job-1', status: 'done' }],
    pauses: [],
  };

  function rowsFor(table: unknown): Array<Record<string, unknown>> {
    if (table === activities) return store.activities;
    if (table === activityLaps) return store.laps;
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
          storedTitle: null,
          startedAt: twoHoursAgo,
          distanceM: 10000,
          elapsedSec: 3000,
          movingSec: 3000,
          avgPaceSec: 300,
          ngpSec: 295,
          avgHr: 152,
          rtss: '70.00',
          hrtss: '68.00',
          hrDriftPct: '2.50',
          zoneSeconds: { z1: 300, z2: 1800, z3: 600, z4: 300, z5: 0 },
          impactAnalysis: { level: 'sedang', verdict: 'extra' },
          isEstimated: false,
          matchStatus: 'unlinked',
          plannedSessionId: null,
        },
      ],
      laps: [
        { activityId: 'act-1', lapIndex: 1, distanceM: 1000, avgPaceSec: 302, avgHr: 145 },
        { activityId: 'act-1', lapIndex: 2, distanceM: 1000, avgPaceSec: 298, avgHr: 154 },
      ],
      wellness: [
        {
          date: todayStr,
          sleepScore: 85,
          sleepSec: 27000,
          rhr: 50,
          dailyLoad: '70.00',
          ctl: '42.00',
          atl: '48.00',
          tsb: '-6.00',
          readinessScore: 78,
          readinessStatus: 'optimal',
        },
      ],
      pbs: [
        {
          activityId: 'act-1',
          distanceBucket: '10k',
          elapsedSec: 3000,
          achievedAt: twoHoursAgo,
        },
      ],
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
    expect(home.tileDetails.recovery).toMatchObject({
      latestActivityId: 'act-1',
      latestActivityTitle: '10K',
      latestLoad: 70,
      z4PlusZ5Min: 5,
      hrDriftPct: 2.5,
      sleepModifierPct: 0,
    });
    expect(home.tileDetails.readiness).toMatchObject({
      score: 78,
      status: 'optimal',
      tsb: -6,
      sleepScore: 85,
      rhrToday: 50,
      rhrBaseline14d: 50,
      rhrDelta: 0,
      weightsUsed: { tsb: 40, sleep: 30, rhr: 30 },
      redistributed: false,
    });
    expect(home.tileDetails.trainingLoad).toMatchObject({
      todayLoad: 70,
      atl: 48,
      ctl: 42,
      tsb: -6,
      formStatus: 'optimal',
    });
    expect(home.tileDetails.sleep).toMatchObject({
      score: 85,
      sleepSec: 27000,
      date: todayStr,
      source: 'intervals_icu',
      recoveryEffectLabel: 'Mempercepat pulih (-10%)',
    });
    expect(home.latestActivitySplits).toHaveLength(2);
    expect(home.recentActivities).toHaveLength(1);
    expect(home.recentActivities[0].runTypeLabel).toBe('Easy');
    expect(home.recentActivities[0].title).toBe('10K');
    expect(home.recentActivities[0].pbBadges).toEqual(['10k']);
    expect(home.modeTile.mode).toBe('free');
    expect(home.modeTile.weeklyTargetDistanceM).toBe(20000);
    expect(home.modeTile.weeklyTargetSource).toBe('auto');
    expect(
      (home.modeTile.dailySuggestion as { type: string }).type,
    ).toBe('rest');
    expect(home.syncStatus.intervalsConnected).toBe(true);

    // Training mode payload check
    const todayWib = new Date(now.getTime() + 7 * 3_600_000)
      .toISOString()
      .slice(0, 10);
    const futureEvent = new Date(now.getTime() + 28 * 86_400_000)
      .toISOString()
      .slice(0, 10);
    const startBlock = new Date(now.getTime() - 7 * 86_400_000)
      .toISOString()
      .slice(0, 10);

    const { db: trainDb } = createWellnessMockDb({
      blocks: [
        {
          id: 'blk-1',
          userId: 'u1',
          eventName: 'Half Marathon',
          eventDistanceM: 21097.5,
          eventDate: futureEvent,
          methodology: 'threshold',
          status: 'active',
          recoveryEndDate: null,
          createdAt: now,
        },
      ],
      planned: [
        {
          id: 'ps-done',
          blockId: 'blk-1',
          scheduledDate: startBlock,
          sessionType: 'easy',
          title: 'Easy 6 km',
          targetDistanceM: 6000,
          status: 'completed',
        },
        {
          id: 'ps-missed',
          blockId: 'blk-1',
          scheduledDate: startBlock,
          sessionType: 'threshold',
          title: 'Threshold 8 km',
          targetDistanceM: 8000,
          status: 'needs_confirmation',
        },
        {
          id: 'ps-next',
          blockId: 'blk-1',
          scheduledDate: todayWib,
          sessionType: 'long',
          title: 'Long Run 14 km',
          targetDistanceM: 14000,
          status: 'scheduled',
        },
      ],
      pbs: [
        {
          activityId: 'act-1',
          distanceBucket: '10k',
          elapsedSec: 3000,
          achievedAt: twoHoursAgo,
        },
      ],
    });

    const trainService = new WellnessService(
      { db: trainDb } as unknown as DatabaseService,
      { resolveAppMode: async () => 'training' } as unknown as MetricsService,
    );

    const trainHome = await trainService.getHomeSummary('u1');
    expect(trainHome.appMode).toBe('training');
    const block = trainHome.modeTile.block as Record<string, unknown>;
    expect(block.totalWeeks).toBeGreaterThanOrEqual(4);
    expect(block.currentWeek).toBeGreaterThanOrEqual(1);
    expect(block.progressPct).toBe(33);
    expect(block.estimatedFinishSec).toBeTypeOf('number');
    expect(block.weeklyTargetDistanceM).toBe(14000);
    expect(
      (trainHome.modeTile.pendingMissedSession as { id: string }).id,
    ).toBe('ps-missed');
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
