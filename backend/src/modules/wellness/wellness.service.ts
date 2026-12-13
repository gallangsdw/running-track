import { Inject, Injectable, Optional } from '@nestjs/common';
import { and, asc, desc, eq, gte, inArray, isNull } from 'drizzle-orm';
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
import { GearService } from '../gear/gear.service';
import {
  PB_BUCKETS,
  ZoneModel,
  buildHomeTileDetails,
  computeDailySuggestion,
  computeRecoveryHours,
  getFormStatus,
  getReadinessStatusInfo,
  resolveRunTypeAndTitle,
  resolveWeeklyTargetDistanceM,
  resolveZoneBoundaries,
} from '../metrics/engine';
import { MetricsService } from '../metrics/metrics.service';
import {
  computeBlockProgress,
  computeEstimatedFinishSec,
} from '../plan/engine';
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

function formatWibDate(date: Date): string {
  return new Date(date.getTime() + 7 * 3_600_000).toISOString().slice(0, 10);
}

function getIsoWeekStartYmd(ymd: string): string {
  return getIsoMondayDate(new Date(`${ymd}T00:00:00Z`));
}

function addDaysYmd(ymd: string, days: number): string {
  const ms = Date.parse(`${ymd}T00:00:00Z`);
  return new Date(ms + days * 86_400_000).toISOString().slice(0, 10);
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
    const todayWibDate = formatWibDate(now);
    const currentIsoWeekStart = getIsoWeekStartYmd(todayWibDate);
    const currentIsoWeekEnd = addDaysYmd(currentIsoWeekStart, 6);
    const thirtyFiveDaysAgo = new Date(now.getTime() - 35 * 86_400_000);
    const thirtyDaysAgoMs = now.getTime() - 30 * 86_400_000;

    const [
      appMode,
      recentRows,
      wellnessRows,
      settingsRows,
      integrationRows,
      latestJobRows,
      windowActivities,
    ] = await Promise.all([
      this.metricsService.resolveAppMode(userId),
      db
        .select({
          id: activities.id,
          storedTitle: activities.title,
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
          plannedSessionId: activities.plannedSessionId,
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
          id: activities.id,
          startedAt: activities.startedAt,
          distanceM: activities.distanceM,
          movingSec: activities.movingSec,
          ngpSec: activities.ngpSec,
          rtss: activities.rtss,
          hrtss: activities.hrtss,
          zoneSeconds: activities.zoneSeconds,
          impactAnalysis: activities.impactAnalysis,
          matchStatus: activities.matchStatus,
        })
        .from(activities)
        .where(
          and(
            eq(activities.userId, userId),
            gte(activities.startedAt, thirtyFiveDaysAgo),
          ),
        ),
    ]);

    const recentIds = recentRows.map((r) => r.id);
    const recentPlannedIds = Array.from(
      new Set(
        recentRows
          .map((r) => r.plannedSessionId)
          .filter((id): id is string => Boolean(id)),
      ),
    );

    const [pbRowsForRecent, lapRowsForRecent, linkedPlannedRows] =
      await Promise.all([
        recentIds.length > 0
          ? db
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
              )
          : Promise.resolve([]),
        recentIds.length > 0
          ? db
              .select({
                activityId: activityLaps.activityId,
                lapIndex: activityLaps.lapIndex,
                distanceM: activityLaps.distanceM,
                avgPaceSec: activityLaps.avgPaceSec,
                avgHr: activityLaps.avgHr,
              })
              .from(activityLaps)
              .where(inArray(activityLaps.activityId, recentIds))
              .orderBy(asc(activityLaps.lapIndex))
          : Promise.resolve([]),
        recentPlannedIds.length > 0
          ? db
              .select({
                id: plannedSessions.id,
                sessionType: plannedSessions.sessionType,
                title: plannedSessions.title,
              })
              .from(plannedSessions)
              .where(inArray(plannedSessions.id, recentPlannedIds))
          : Promise.resolve([]),
      ]);

    const lapsByActivity = new Map<
      string,
      Array<{
        lapIndex: number;
        distanceM: number;
        avgPaceSec: number | null;
        avgHr: number | null;
      }>
    >();
    for (const lap of lapRowsForRecent) {
      const list = lapsByActivity.get(lap.activityId) ?? [];
      list.push({
        lapIndex: lap.lapIndex,
        distanceM: lap.distanceM,
        avgPaceSec: lap.avgPaceSec ?? null,
        avgHr: lap.avgHr ?? null,
      });
      lapsByActivity.set(lap.activityId, list);
    }

    const plannedById = new Map(linkedPlannedRows.map((p) => [p.id, p]));

    // Agregat historis 30–35 hari untuk helper v1.1 (Free + Training + runTypeLabel)
    const last30dDistances: number[] = [];
    const recent30dNgpSecs: number[] = [];
    const currentWeekActivities: typeof windowActivities = [];
    const completedWeekMap = new Map<string, number>();

    for (const act of windowActivities) {
      if (act.startedAt.getTime() >= thirtyDaysAgoMs) {
        if (act.distanceM > 0) {
          last30dDistances.push(act.distanceM);
        }
        if (act.distanceM >= 5000 && act.ngpSec && act.ngpSec > 0) {
          recent30dNgpSecs.push(act.ngpSec);
        }
      }
      const actWib = formatWibDate(act.startedAt);
      const actWeekStart = getIsoWeekStartYmd(actWib);
      if (actWeekStart === currentIsoWeekStart) {
        currentWeekActivities.push(act);
      } else if (actWeekStart < currentIsoWeekStart) {
        completedWeekMap.set(
          actWeekStart,
          (completedWeekMap.get(actWeekStart) ?? 0) + act.distanceM,
        );
      }
    }

    const avgRunDistance30dM =
      last30dDistances.length > 0
        ? last30dDistances.reduce((sum, d) => sum + d, 0) /
          last30dDistances.length
        : null;

    const completedIsoWeekDistancesM = Array.from(completedWeekMap.entries())
      .sort((a, b) => b[0].localeCompare(a[0]))
      .slice(0, 4)
      .map(([, dist]) => dist);

    const avgWeeklyDistance4wM =
      completedIsoWeekDistancesM.length > 0
        ? completedIsoWeekDistancesM.reduce((sum, d) => sum + d, 0) /
          completedIsoWeekDistancesM.length
        : null;

    const latestWellness = wellnessRows[0] ?? null;
    const todayWellness = wellnessRows.find((w) => w.date === todayDate) ?? null;

    // Live decayed recovery hours dari aktivitas terbaru
    let recoveryHours = 0;
    let latestLoad: number | null = null;
    let latestZ4PlusZ5Min: number | null = null;
    let latestHrDriftPct: number | null = null;
    let latestHoursElapsed: number | null = null;
    let latestNextDaySleep: number | null = null;
    const latestRun = recentRows[0];
    if (latestRun) {
      latestLoad = Number(latestRun.rtss ?? 0);
      const zs = latestRun.zoneSeconds ?? { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
      latestZ4PlusZ5Min = (zs.z4 + zs.z5) / 60;
      latestHrDriftPct =
        latestRun.hrDriftPct !== null && latestRun.hrDriftPct !== undefined
          ? Number(latestRun.hrDriftPct)
          : null;
      const finishedMs =
        latestRun.startedAt.getTime() + latestRun.elapsedSec * 1000;
      latestHoursElapsed = Math.max(0, (now.getTime() - finishedMs) / 3_600_000);
      const runDate = latestRun.startedAt.toISOString().slice(0, 10);
      latestNextDaySleep =
        wellnessRows.find(
          (w) => w.date > runDate && w.sleepScore !== null,
        )?.sleepScore ?? null;

      recoveryHours = computeRecoveryHours({
        load: latestLoad,
        z4PlusZ5Min: latestZ4PlusZ5Min,
        hrDriftPct: latestHrDriftPct,
        nextDaySleepScore: latestNextDaySleep,
        hoursElapsed: latestHoursElapsed,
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

    const sleepWellnessRow =
      (todayWellness?.sleepScore !== null &&
      todayWellness?.sleepScore !== undefined
        ? todayWellness
        : wellnessRows.find((w) => w.sleepScore !== null)) ?? null;
    const sleepScore = sleepWellnessRow?.sleepScore ?? null;

    const settingsRow = settingsRows[0];
    const metricsConfig = this.metricsService.loadUserMetricsConfig
      ? await this.metricsService.loadUserMetricsConfig(userId)
      : {
          zoneModel: (settingsRow?.zoneModel as ZoneModel) ?? 'hr_zones',
          thresholdPaceSec: settingsRow?.thresholdPaceSec ?? null,
          lthr: settingsRow?.lthr ?? null,
          hrMax: settingsRow?.hrMax ?? null,
          vdot:
            settingsRow?.vdot !== null && settingsRow?.vdot !== undefined
              ? Number(settingsRow.vdot)
              : null,
          targetRaceDistanceM: settingsRow?.targetRaceDistanceM ?? null,
          targetRaceTimeSec: settingsRow?.targetRaceTimeSec ?? null,
        };
    const zoneBoundaries = resolveZoneBoundaries(metricsConfig);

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

      const [blockSessions, allPbRows] = activeBlock
        ? await Promise.all([
            db
              .select()
              .from(plannedSessions)
              .where(eq(plannedSessions.blockId, activeBlock.id))
              .orderBy(asc(plannedSessions.scheduledDate)),
            db
              .select({
                distanceBucket: personalBests.distanceBucket,
                elapsedSec: personalBests.elapsedSec,
                achievedAt: personalBests.achievedAt,
              })
              .from(personalBests)
              .where(eq(personalBests.userId, userId)),
          ])
        : [[], []];

      const nextSession =
        blockSessions.find(
          (s) => s.status === 'scheduled' && s.scheduledDate >= todayWibDate,
        ) ?? null;

      const missedCandidates = blockSessions.filter(
        (s) => s.status === 'needs_confirmation',
      );
      const latestMissed =
        missedCandidates.length > 0
          ? missedCandidates[missedCandidates.length - 1]
          : null;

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

      let blockMeta: Record<string, unknown> | null = null;
      if (activeBlock) {
        const blockStartDate =
          blockSessions[0]?.scheduledDate ?? formatWibDate(activeBlock.createdAt);
        const nonRestSessions = blockSessions.filter(
          (s) => s.sessionType !== 'rest',
        );
        const completedNonRest = nonRestSessions.filter(
          (s) => s.status === 'completed',
        ).length;
        const progress = computeBlockProgress({
          blockStartDate,
          eventDate: activeBlock.eventDate,
          todayWibDate,
          totalNonRestSessions: nonRestSessions.length,
          completedNonRestSessions: completedNonRest,
        });
        const estimatedFinishSec = computeEstimatedFinishSec({
          eventDistanceM: activeBlock.eventDistanceM,
          recentPbs: allPbRows,
          thresholdPaceSec: settingsRow?.thresholdPaceSec ?? null,
          recent30dNgpSecs,
          avgWeeklyDistance4wM,
          now,
        });

        const currentWeekSessions = blockSessions.filter(
          (s) =>
            s.scheduledDate >= currentIsoWeekStart &&
            s.scheduledDate <= currentIsoWeekEnd &&
            s.status !== 'skipped' &&
            typeof s.targetDistanceM === 'number',
        );
        const blockWeeklyTargetDistanceM =
          currentWeekSessions.length > 0
            ? currentWeekSessions.reduce(
                (sum, s) => sum + (s.targetDistanceM ?? 0),
                0,
              )
            : null;

        blockMeta = {
          id: activeBlock.id,
          eventName: activeBlock.eventName,
          eventDistanceM: activeBlock.eventDistanceM,
          eventDate: activeBlock.eventDate,
          daysUntilEvent,
          methodology: activeBlock.methodology,
          status: activeBlock.status,
          recoveryEndDate: activeBlock.recoveryEndDate,
          currentWeek: progress.currentWeek,
          totalWeeks: progress.totalWeeks,
          progressPct: progress.progressPct,
          estimatedFinishSec,
          weeklyTargetDistanceM: blockWeeklyTargetDistanceM,
        };
      }

      const apparelSuggestions =
        nextSession && this.gearService
          ? await this.gearService.getApparelSuggestionsForSessionType(
              userId,
              nextSession.sessionType as SessionType,
            )
          : [];

      modeTile = {
        mode: appMode,
        block: blockMeta,
        nextSession,
        pendingMissedSession: latestMissed
          ? {
              id: latestMissed.id,
              scheduledDate: latestMissed.scheduledDate,
              title: latestMissed.title,
              sessionType: latestMissed.sessionType,
              targetDistanceM: latestMissed.targetDistanceM ?? null,
            }
          : null,
        apparelSuggestions,
      };
    } else {
      const weeklyDistanceM = Math.round(
        currentWeekActivities.reduce((s, a) => s + a.distanceM, 0),
      );
      const weeklyDurationSec = Math.round(
        currentWeekActivities.reduce((s, a) => s + a.movingSec, 0),
      );
      const weeklyLoad = Math.round(
        currentWeekActivities.reduce(
          (s, a) => s + Number(a.rtss ?? a.hrtss ?? 0),
          0,
        ),
      );

      const { weeklyTargetDistanceM, weeklyTargetSource } =
        resolveWeeklyTargetDistanceM({
          userWeeklyTargetDistanceM: settingsRow?.weeklyTargetDistanceM ?? null,
          completedIsoWeekDistancesM,
        });

      const wibTodayUtc = new Date(`${todayWibDate}T00:00:00Z`).getUTCDay();
      const remainingDaysInIsoWeek = wibTodayUtc === 0 ? 1 : 8 - wibTodayUtc;
      const isWeekendWib = wibTodayUtc === 0 || wibTodayUtc === 6;

      let hasHardRunInLast36h = false;
      let hasHighIntensityInLast48h = false;
      let hasLongRunThisIsoWeek = false;

      for (const act of windowActivities) {
        const ageHours = (now.getTime() - act.startedAt.getTime()) / 3_600_000;
        const level = act.impactAnalysis?.level;
        const isHardImpact = level === 'berat' || level === 'sangat_berat';
        const classified = resolveRunTypeAndTitle({
          matchStatus: act.matchStatus,
          distanceM: act.distanceM,
          movingSec: act.movingSec,
          rtss: act.rtss !== null ? Number(act.rtss) : null,
          zoneSeconds: act.zoneSeconds,
          avgRunDistance30dM,
        });

        if (ageHours <= 36 && isHardImpact) {
          hasHardRunInLast36h = true;
        }
        if (
          ageHours <= 48 &&
          (isHardImpact ||
            classified.runTypeLabel === 'Threshold' ||
            classified.runTypeLabel === 'Interval')
        ) {
          hasHighIntensityInLast48h = true;
        }
        const actWeekStart = getIsoWeekStartYmd(formatWibDate(act.startedAt));
        if (
          actWeekStart === currentIsoWeekStart &&
          classified.runTypeLabel === 'Long Run'
        ) {
          hasLongRunThisIsoWeek = true;
        }
      }

      const dailySuggestion = computeDailySuggestion({
        recoveryHours,
        readinessScore,
        readinessStatus: readiness.status,
        tsb: trainingLoad.tsb,
        hasHardRunInLast36h,
        hasHighIntensityInLast48h,
        isWeekendWib,
        hasLongRunThisIsoWeek,
        weeklyDistanceM,
        weeklyTargetDistanceM,
        remainingDaysInIsoWeek,
        boundaries: zoneBoundaries,
      });

      modeTile = {
        mode: 'free',
        weeklyDistanceM,
        weeklyDurationSec,
        weeklyLoad,
        weeklyRunCount: currentWeekActivities.length,
        weeklyTargetDistanceM,
        weeklyTargetSource,
        dailySuggestion,
      };
    }

    // PB badges & runTypeLabel + title untuk 10 aktivitas terbaru
    const pbByActivity = new Map<string, string[]>();
    for (const pb of pbRowsForRecent) {
      const list = pbByActivity.get(pb.activityId) ?? [];
      list.push(pb.distanceBucket);
      pbByActivity.set(pb.activityId, list);
    }

    const recentActivities = recentRows.map((r) => {
      const rtssVal = r.rtss !== null ? Number(r.rtss) : null;
      const linkedSession = r.plannedSessionId
        ? plannedById.get(r.plannedSessionId)
        : undefined;
      const lapPaces = (lapsByActivity.get(r.id) ?? []).map(
        (l) => l.avgPaceSec,
      );
      const resolved = resolveRunTypeAndTitle({
        matchStatus: r.matchStatus,
        plannedSessionType: linkedSession?.sessionType ?? null,
        plannedSessionTitle: linkedSession?.title ?? null,
        storedTitle: r.storedTitle ?? null,
        distanceM: r.distanceM,
        movingSec: r.movingSec,
        rtss: rtssVal,
        zoneSeconds: r.zoneSeconds,
        lapAvgPacesSec: lapPaces,
        avgRunDistance30dM,
      });

      return {
        id: r.id,
        title: resolved.title,
        runTypeLabel: resolved.runTypeLabel,
        startedAt: r.startedAt,
        distanceM: r.distanceM,
        elapsedSec: r.elapsedSec,
        movingSec: r.movingSec,
        avgPaceSec: r.avgPaceSec,
        avgHr: r.avgHr,
        rtss: rtssVal,
        isEstimated: r.isEstimated,
        matchStatus: r.matchStatus,
        impactAnalysis: r.impactAnalysis,
        pbBadges: pbByActivity.get(r.id) ?? [],
      };
    });

    const latestActivitySplits = recentRows[0]
      ? (lapsByActivity.get(recentRows[0].id) ?? [])
      : [];

    const integration = integrationRows[0];
    const rhrToday =
      todayWellness?.rhr ?? latestWellness?.rhr ?? null;
    const rhr14DayHistory = wellnessRows
      .map((w) => w.rhr)
      .filter((v): v is number => v !== null && v > 0);

    const tileDetails = buildHomeTileDetails({
      recovery: {
        recoveryHours,
        latestActivityId: latestRun?.id ?? null,
        latestActivityTitle: recentActivities[0]?.title ?? null,
        latestLoad,
        z4PlusZ5Min: latestZ4PlusZ5Min,
        hrDriftPct: latestHrDriftPct,
        nextDaySleepScore: latestNextDaySleep,
        hoursElapsed: latestHoursElapsed,
      },
      readiness: {
        score: readiness.score,
        status: readiness.status,
        tsb: trainingLoad.tsb,
        sleepScore,
        rhrToday,
        rhr14DayHistory,
      },
      trainingLoad,
      sleep: {
        score: sleepScore,
        sleepSec: sleepWellnessRow?.sleepSec ?? null,
        date: sleepWellnessRow?.date ?? null,
      },
    });

    return {
      appMode,
      tiles: {
        recoveryHours,
        readiness,
        trainingLoad,
        sleepScore,
      },
      tileDetails,
      modeTile,
      latestActivitySplits,
      recentActivities,
      syncStatus: {
        intervalsConnected:
          Boolean(integration) && integration.status !== 'disconnected',
        lastSyncAt: integration?.lastSyncAt ?? null,
        latestJob: latestJobRows[0] ?? null,
      },
      homeTilePrefs: settingsRow?.homeTilePrefs ?? null,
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
