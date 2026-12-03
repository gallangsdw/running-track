import { Inject, Injectable, Optional } from '@nestjs/common';
import { and, asc, desc, eq, gte, inArray, isNull } from 'drizzle-orm';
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
import { GearService } from '../gear/gear.service';
import {
  PB_BUCKETS,
  computeRecoveryHours,
  getFormStatus,
  getReadinessStatusInfo,
} from '../metrics/engine';
import { MetricsService } from '../metrics/metrics.service';
import { SessionType } from '../plan/engine/types';

export type PerformanceRange = '4w' | '3m' | '6m' | '1y';

function rangeToDays(range: PerformanceRange): number {
  switch (range) {
    case '4w':
      return 28;
    case '3m':
      return 90;
    case '6m':
      return 180;
    case '1y':
      return 365;
  }
}

function getIsoMondayDate(date: Date): string {
  const utc = new Date(
    Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()),
  );
  const day = utc.getUTCDay(); // 0=Sun..6=Sat
  const diff = day === 0 ? -6 : 1 - day;
  utc.setUTCDate(utc.getUTCDate() + diff);
  return utc.toISOString().slice(0, 10);
}

@Injectable()
export class WellnessService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(MetricsService) private readonly metricsService: MetricsService,
    @Optional() @Inject(GearService) private readonly gearService?: GearService,
  ) {}

  async getHomeSummary(userId: string) {
    const db = this.databaseService.db;
    const now = new Date();
    const todayDate = now.toISOString().slice(0, 10);
    const sevenDaysAgo = new Date(now.getTime() - 7 * 86_400_000);

    const [
      appMode,
      recentRows,
      wellnessRows,
      settingsRows,
      integrationRows,
      latestJobRows,
      weeklyActivities,
    ] = await Promise.all([
      this.metricsService.resolveAppMode(userId),
      db
        .select({
          id: activities.id,
          startedAt: activities.startedAt,
          distanceM: activities.distanceM,
          elapsedSec: activities.elapsedSec,
          movingSec: activities.movingSec,
          avgPaceSec: activities.avgPaceSec,
          avgHr: activities.avgHr,
          rtss: activities.rtss,
          hrDriftPct: activities.hrDriftPct,
          zoneSeconds: activities.zoneSeconds,
          impactAnalysis: activities.impactAnalysis,
          isEstimated: activities.isEstimated,
          matchStatus: activities.matchStatus,
        })
        .from(activities)
        .where(eq(activities.userId, userId))
        .orderBy(desc(activities.startedAt))
        .limit(10),
      db
        .select()
        .from(dailyWellness)
        .where(eq(dailyWellness.userId, userId))
        .orderBy(desc(dailyWellness.date))
        .limit(14),
      db
        .select()
        .from(userTrainingSettings)
        .where(eq(userTrainingSettings.userId, userId))
        .limit(1),
      db
        .select({
          status: userIntegrations.status,
          lastSyncAt: userIntegrations.lastSyncAt,
        })
        .from(userIntegrations)
        .where(
          and(
            eq(userIntegrations.userId, userId),
            eq(userIntegrations.provider, 'intervals_icu'),
          ),
        )
        .limit(1),
      db
        .select()
        .from(syncJobs)
        .where(eq(syncJobs.userId, userId))
        .orderBy(desc(syncJobs.updatedAt))
        .limit(1),
      db
        .select({
          distanceM: activities.distanceM,
          movingSec: activities.movingSec,
          rtss: activities.rtss,
          hrtss: activities.hrtss,
        })
        .from(activities)
        .where(
          and(
            eq(activities.userId, userId),
            gte(activities.startedAt, sevenDaysAgo),
          ),
        ),
    ]);

    const latestWellness = wellnessRows[0] ?? null;
    const todayWellness = wellnessRows.find((w) => w.date === todayDate) ?? null;

    // Live decayed recovery hours dari aktivitas terbaru
    let recoveryHours = 0;
    const latestRun = recentRows[0];
    if (latestRun) {
      const load = Number(latestRun.rtss ?? 0);
      const zs = latestRun.zoneSeconds ?? { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
      const z4PlusZ5Min = (zs.z4 + zs.z5) / 60;
      const drift =
        latestRun.hrDriftPct !== null && latestRun.hrDriftPct !== undefined
          ? Number(latestRun.hrDriftPct)
          : null;
      const finishedMs =
        latestRun.startedAt.getTime() + latestRun.elapsedSec * 1000;
      const hoursElapsed = Math.max(0, (now.getTime() - finishedMs) / 3_600_000);
      const runDate = latestRun.startedAt.toISOString().slice(0, 10);
      const nextDaySleep =
        wellnessRows.find(
          (w) => w.date > runDate && w.sleepScore !== null,
        )?.sleepScore ?? null;

      recoveryHours = computeRecoveryHours({
        load,
        z4PlusZ5Min,
        hrDriftPct: drift,
        nextDaySleepScore: nextDaySleep,
        hoursElapsed,
      });
    }

    const readinessScore = latestWellness?.readinessScore ?? null;
    const readiness =
      readinessScore !== null
        ? {
            score: readinessScore,
            ...getReadinessStatusInfo(readinessScore),
          }
        : {
            score: null,
            status: null,
            statusLabel: 'Belum tersedia',
          };

    const trainingLoad = {
      todayLoad: todayWellness ? Number(todayWellness.dailyLoad) : 0,
      atl: latestWellness?.atl ? Number(latestWellness.atl) : 0,
      ctl: latestWellness?.ctl ? Number(latestWellness.ctl) : 0,
      tsb: latestWellness?.tsb ? Number(latestWellness.tsb) : 0,
    };

    const sleepScore =
      todayWellness?.sleepScore ??
      wellnessRows.find((w) => w.sleepScore !== null)?.sleepScore ??
      null;

    // Mode tile payload
    let modeTile: Record<string, unknown>;
    if (appMode === 'jeda') {
      const [activePause] = await db
        .select()
        .from(pausePeriods)
        .where(
          and(eq(pausePeriods.userId, userId), isNull(pausePeriods.endedAt)),
        )
        .orderBy(desc(pausePeriods.startedAt))
        .limit(1);

      modeTile = {
        mode: 'jeda',
        pause: activePause ?? null,
      };
    } else if (appMode === 'training' || appMode === 'recovery') {
      const [activeBlock] = await db
        .select()
        .from(trainingBlocks)
        .where(
          and(
            eq(trainingBlocks.userId, userId),
            inArray(trainingBlocks.status, ['active', 'recovery']),
          ),
        )
        .limit(1);

      const todayWibDate = new Date(now.getTime() + 7 * 3_600_000)
        .toISOString()
        .slice(0, 10);

      const [nextSession] = activeBlock
        ? await db
            .select()
            .from(plannedSessions)
            .where(
              and(
                eq(plannedSessions.blockId, activeBlock.id),
                gte(plannedSessions.scheduledDate, todayWibDate),
                eq(plannedSessions.status, 'scheduled'),
              ),
            )
            .orderBy(asc(plannedSessions.scheduledDate))
            .limit(1)
        : [];

      const daysUntilEvent = activeBlock
        ? Math.max(
            0,
            Math.ceil(
              (Date.parse(`${activeBlock.eventDate}T00:00:00Z`) -
                Date.parse(`${todayWibDate}T00:00:00Z`)) /
                86_400_000,
            ),
          )
        : null;

      const apparelSuggestions =
        nextSession && this.gearService
          ? await this.gearService.getApparelSuggestionsForSessionType(
              userId,
              nextSession.sessionType as SessionType,
            )
          : [];

      modeTile = {
        mode: appMode,
        block: activeBlock
          ? {
              id: activeBlock.id,
              eventName: activeBlock.eventName,
              eventDistanceM: activeBlock.eventDistanceM,
              eventDate: activeBlock.eventDate,
              daysUntilEvent,
              methodology: activeBlock.methodology,
              status: activeBlock.status,
              recoveryEndDate: activeBlock.recoveryEndDate,
            }
          : null,
        nextSession: nextSession ?? null,
        apparelSuggestions,
      };
    } else {
      const weeklyDistanceM = weeklyActivities.reduce(
        (s, a) => s + a.distanceM,
        0,
      );
      const weeklyDurationSec = weeklyActivities.reduce(
        (s, a) => s + a.movingSec,
        0,
      );
      const weeklyLoad = weeklyActivities.reduce(
        (s, a) => s + Number(a.rtss ?? a.hrtss ?? 0),
        0,
      );
      modeTile = {
        mode: 'free',
        weeklyDistanceM: Math.round(weeklyDistanceM),
        weeklyDurationSec: Math.round(weeklyDurationSec),
        weeklyLoad: Math.round(weeklyLoad),
        weeklyRunCount: weeklyActivities.length,
      };
    }

    // PB badges untuk 10 aktivitas terbaru
    const recentIds = recentRows.map((r) => r.id);
    const pbByActivity = new Map<string, string[]>();
    if (recentIds.length > 0) {
      const pbs = await db
        .select({
          activityId: personalBests.activityId,
          distanceBucket: personalBests.distanceBucket,
        })
        .from(personalBests)
        .where(
          and(
            eq(personalBests.userId, userId),
            inArray(personalBests.activityId, recentIds),
          ),
        );
      for (const pb of pbs) {
        const list = pbByActivity.get(pb.activityId) ?? [];
        list.push(pb.distanceBucket);
        pbByActivity.set(pb.activityId, list);
      }
    }

    const recentActivities = recentRows.map((r) => ({
      id: r.id,
      startedAt: r.startedAt,
      distanceM: r.distanceM,
      elapsedSec: r.elapsedSec,
      movingSec: r.movingSec,
      avgPaceSec: r.avgPaceSec,
      avgHr: r.avgHr,
      rtss: r.rtss !== null ? Number(r.rtss) : null,
      isEstimated: r.isEstimated,
      matchStatus: r.matchStatus,
      impactAnalysis: r.impactAnalysis,
      pbBadges: pbByActivity.get(r.id) ?? [],
    }));

    const integration = integrationRows[0];

    return {
      appMode,
      tiles: {
        recoveryHours,
        readiness,
        trainingLoad,
        sleepScore,
      },
      modeTile,
      recentActivities,
      syncStatus: {
        intervalsConnected:
          Boolean(integration) && integration.status !== 'disconnected',
        lastSyncAt: integration?.lastSyncAt ?? null,
        latestJob: latestJobRows[0] ?? null,
      },
      homeTilePrefs: settingsRows[0]?.homeTilePrefs ?? null,
    };
  }

  async getPerformanceOverview(userId: string, range: PerformanceRange) {
    const db = this.databaseService.db;
    const days = rangeToDays(range);
    const endDateObj = new Date();
    const startDateObj = new Date(endDateObj.getTime() - days * 86_400_000);
    const startDateStr = startDateObj.toISOString().slice(0, 10);
    const endDateStr = endDateObj.toISOString().slice(0, 10);

    const [wellnessRows, activityRows] = await Promise.all([
      db
        .select()
        .from(dailyWellness)
        .where(
          and(
            eq(dailyWellness.userId, userId),
            gte(dailyWellness.date, startDateStr),
          ),
        )
        .orderBy(asc(dailyWellness.date)),
      db
        .select({
          id: activities.id,
          startedAt: activities.startedAt,
          distanceM: activities.distanceM,
          movingSec: activities.movingSec,
          avgPaceSec: activities.avgPaceSec,
          avgHr: activities.avgHr,
          rtss: activities.rtss,
          efficiencyFactor: activities.efficiencyFactor,
          zoneSeconds: activities.zoneSeconds,
          isEstimated: activities.isEstimated,
        })
        .from(activities)
        .where(
          and(
            eq(activities.userId, userId),
            gte(activities.startedAt, startDateObj),
          ),
        )
        .orderBy(asc(activities.startedAt)),
    ]);

    const pmcSeries = wellnessRows.map((w) => ({
      date: w.date,
      dailyLoad: Number(w.dailyLoad ?? 0),
      ctl: Number(w.ctl ?? 0),
      atl: Number(w.atl ?? 0),
      tsb: Number(w.tsb ?? 0),
    }));

    const latestPmc = pmcSeries[pmcSeries.length - 1];
    const currentCtl = latestPmc?.ctl ?? 0;
    const currentAtl = latestPmc?.atl ?? 0;
    const currentTsb = latestPmc?.tsb ?? 0;
    const form = getFormStatus(currentTsb);

    // Agregasi volume & zona mingguan (Senin-Minggu)
    const weeklyMap = new Map<
      string,
      {
        weekStart: string;
        distanceM: number;
        durationSec: number;
        load: number;
        runCount: number;
        z1: number;
        z2: number;
        z3: number;
        z4: number;
        z5: number;
      }
    >();

    const efficiencyTrend: Array<{
      activityId: string;
      date: string;
      efficiencyFactor: number;
      avgPaceSec: number | null;
      avgHr: number | null;
    }> = [];

    for (const act of activityRows) {
      const weekStart = getIsoMondayDate(act.startedAt);
      const bucket = weeklyMap.get(weekStart) ?? {
        weekStart,
        distanceM: 0,
        durationSec: 0,
        load: 0,
        runCount: 0,
        z1: 0,
        z2: 0,
        z3: 0,
        z4: 0,
        z5: 0,
      };

      bucket.distanceM += act.distanceM;
      bucket.durationSec += act.movingSec;
      bucket.load += Number(act.rtss ?? 0);
      bucket.runCount += 1;

      const zs = act.zoneSeconds ?? { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
      bucket.z1 += zs.z1;
      bucket.z2 += zs.z2;
      bucket.z3 += zs.z3;
      bucket.z4 += zs.z4;
      bucket.z5 += zs.z5;

      weeklyMap.set(weekStart, bucket);

      // Grafik "Pace pada HR sama" (EF pada lari aerobik >= 30 mnt, Z2+Z3 dominan)
      const totalZoneSec = zs.z1 + zs.z2 + zs.z3 + zs.z4 + zs.z5;
      const aerobicShare =
        totalZoneSec > 0 ? (zs.z2 + zs.z3) / totalZoneSec : 0;
      if (
        !act.isEstimated &&
        act.movingSec >= 1800 &&
        aerobicShare >= 0.5 &&
        act.efficiencyFactor !== null
      ) {
        efficiencyTrend.push({
          activityId: act.id,
          date: act.startedAt.toISOString().slice(0, 10),
          efficiencyFactor: Number(act.efficiencyFactor),
          avgPaceSec: act.avgPaceSec,
          avgHr: act.avgHr,
        });
      }
    }

    const weeklySorted = Array.from(weeklyMap.values()).sort((a, b) =>
      a.weekStart.localeCompare(b.weekStart),
    );

    const weeklyVolume = weeklySorted.map((w) => ({
      weekStart: w.weekStart,
      distanceM: Math.round(w.distanceM),
      durationSec: Math.round(w.durationSec),
      load: Math.round(w.load * 10) / 10,
      runCount: w.runCount,
    }));

    const weeklyZones = weeklySorted.map((w) => ({
      weekStart: w.weekStart,
      z1: w.z1,
      z2: w.z2,
      z3: w.z3,
      z4: w.z4,
      z5: w.z5,
    }));

    return {
      range,
      startDate: startDateStr,
      endDate: endDateStr,
      current: {
        ctl: currentCtl,
        atl: currentAtl,
        tsb: currentTsb,
        formStatus: form.status,
        formLabel: form.label,
      },
      pmcSeries,
      weeklyVolume,
      weeklyZones,
      efficiencyTrend,
    };
  }

  async getPersonalBests(userId: string) {
    const db = this.databaseService.db;
    const rows = await db
      .select()
      .from(personalBests)
      .where(eq(personalBests.userId, userId));

    const byBucket = new Map(rows.map((r) => [r.distanceBucket, r]));

    return PB_BUCKETS.map((meta) => {
      const record = byBucket.get(meta.bucket);
      if (!record) {
        return {
          distanceBucket: meta.bucket,
          label: meta.label,
          targetDistanceM: meta.targetDistanceM,
          elapsedSec: null,
          paceSecPerKm: null,
          achievedAt: null,
          activityId: null,
        };
      }
      const paceSecPerKm =
        Math.round((record.elapsedSec / (meta.targetDistanceM / 1000)) * 10) /
        10;
      return {
        distanceBucket: meta.bucket,
        label: meta.label,
        targetDistanceM: meta.targetDistanceM,
        elapsedSec: record.elapsedSec,
        paceSecPerKm,
        achievedAt: record.achievedAt,
        activityId: record.activityId,
      };
    });
  }
}
