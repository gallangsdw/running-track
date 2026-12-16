import { Inject, Injectable, Logger } from '@nestjs/common';
import { and, asc, desc, eq, inArray, isNull, sql } from 'drizzle-orm';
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
import { PlannedSessionTarget } from '../impact/engine/impact-engine';
import { ImpactService } from '../impact/impact.service';
import {
  RawActivityPayload,
  RawStreams,
} from '../integrations/providers/data-provider.interface';
import {
  ColumnarStreamFile,
  STREAM_STORAGE,
  StreamStorage,
} from '../integrations/storage/stream-storage.interface';
import {
  ActivityMetricsResult,
  AppMode,
  DetectedPb,
  PmcDay,
  UserMetricsConfig,
  ZoneModel,
  analyzeActivityMetrics,
  computePmcSeries,
  computeReadiness,
  computeRecoveryHours,
  medianNumber,
} from './engine';

const BATCH_UPSERT_SIZE = 100;

@Injectable()
export class MetricsService {
  private readonly logger = new Logger(MetricsService.name);

  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(ImpactService) private readonly impactService: ImpactService,
    @Inject(STREAM_STORAGE) private readonly streamStorage: StreamStorage,
  ) {}

  async loadUserMetricsConfig(userId: string): Promise<UserMetricsConfig> {
    const db = this.databaseService.db;

    const [settings] = await db
      .select()
      .from(userTrainingSettings)
      .where(eq(userTrainingSettings.userId, userId))
      .limit(1);

    const recentRhrRows = await db
      .select({ rhr: dailyWellness.rhr })
      .from(dailyWellness)
      .where(eq(dailyWellness.userId, userId))
      .orderBy(desc(dailyWellness.date))
      .limit(14);

    const rhrValues = recentRhrRows
      .map((r) => r.rhr)
      .filter((v): v is number => v !== null && v > 0);
    const restingHr = medianNumber(rhrValues);

    const zoneModel = (settings?.zoneModel as ZoneModel | undefined) ?? 'hr_zones';

    return {
      zoneModel,
      thresholdPaceSec: settings?.thresholdPaceSec ?? null,
      lthr: settings?.lthr ?? null,
      hrMax: settings?.hrMax ?? null,
      restingHr: restingHr !== null ? Math.round(restingHr) : null,
      vdot:
        settings?.vdot !== null && settings?.vdot !== undefined
          ? Number(settings.vdot)
          : null,
      targetRaceDistanceM: settings?.targetRaceDistanceM ?? null,
      targetRaceTimeSec: settings?.targetRaceTimeSec ?? null,
    };
  }

  async analyzeAndPrepareActivity(
    userId: string,
    payload: RawActivityPayload,
    preloadedConfig?: UserMetricsConfig,
  ): Promise<ActivityMetricsResult> {
    const config =
      preloadedConfig ?? (await this.loadUserMetricsConfig(userId));
    return analyzeActivityMetrics(payload, config);
  }

  async upsertDetectedPbs(
    userId: string,
    activityId: string,
    achievedAt: Date,
    detectedPbs: DetectedPb[],
  ): Promise<void> {
    if (detectedPbs.length === 0) {
      return;
    }

    const db = this.databaseService.db;
    const existingRows = await db
      .select()
      .from(personalBests)
      .where(eq(personalBests.userId, userId));

    const existingByBucket = new Map(
      existingRows.map((row) => [row.distanceBucket, row]),
    );

    for (const pb of detectedPbs) {
      const elapsedSec = Math.max(1, Math.round(pb.elapsedSec));
      const existing = existingByBucket.get(pb.bucket);
      if (!existing) {
        await db
          .insert(personalBests)
          .values({
            userId,
            distanceBucket: pb.bucket,
            activityId,
            elapsedSec,
            achievedAt,
          })
          .onConflictDoNothing();
      } else if (elapsedSec < existing.elapsedSec) {
        await db
          .update(personalBests)
          .set({
            activityId,
            elapsedSec,
            achievedAt,
          })
          .where(eq(personalBests.id, existing.id));
      }
    }
  }

  async resolveAppMode(userId: string): Promise<AppMode> {
    const db = this.databaseService.db;

    const [activePause] = await db
      .select({ id: pausePeriods.id })
      .from(pausePeriods)
      .where(
        and(eq(pausePeriods.userId, userId), isNull(pausePeriods.endedAt)),
      )
      .limit(1);

    if (activePause) {
      return 'jeda';
    }

    const [activeBlock] = await db
      .select({ status: trainingBlocks.status })
      .from(trainingBlocks)
      .where(
        and(
          eq(trainingBlocks.userId, userId),
          inArray(trainingBlocks.status, ['active', 'recovery']),
        ),
      )
      .limit(1);

    if (activeBlock?.status === 'recovery') {
      return 'recovery';
    }
    if (activeBlock?.status === 'active') {
      return 'training';
    }
    return 'free';
  }

  async recomputeUserDailyWellnessAndImpacts(
    userId: string,
    targetActivityIds?: string[],
    driftStartKmByActivityId?: Map<string, number | null>,
  ): Promise<void> {
    const db = this.databaseService.db;
    const todayDate = new Date().toISOString().slice(0, 10);

    const [activityRows, wellnessRows, appMode] = await Promise.all([
      db
        .select({
          id: activities.id,
          startedAt: activities.startedAt,
          distanceM: activities.distanceM,
          movingSec: activities.movingSec,
          rtss: activities.rtss,
          hrtss: activities.hrtss,
          hrDriftPct: activities.hrDriftPct,
          zoneSeconds: activities.zoneSeconds,
          isEstimated: activities.isEstimated,
          matchStatus: activities.matchStatus,
          plannedSessionId: activities.plannedSessionId,
          impactAnalysis: activities.impactAnalysis,
        })
        .from(activities)
        .where(eq(activities.userId, userId))
        .orderBy(asc(activities.startedAt)),
      db
        .select()
        .from(dailyWellness)
        .where(eq(dailyWellness.userId, userId))
        .orderBy(asc(dailyWellness.date)),
      this.resolveAppMode(userId),
    ]);

    if (activityRows.length === 0 && wellnessRows.length === 0) {
      return;
    }

    // Kumpulkan beban harian (Load_d) per tanggal UTC dan aktivitas per tanggal
    const dailyLoadMap = new Map<string, number>();
    const activitiesByDate = new Map<string, typeof activityRows>();

    for (const row of activityRows) {
      const dateKey = row.startedAt.toISOString().slice(0, 10);
      const rtssNum = row.rtss !== null ? Number(row.rtss) : 0;
      const hrtssNum = row.hrtss !== null ? Number(row.hrtss) : 0;
      const load = rtssNum > 0 ? rtssNum : hrtssNum;
      dailyLoadMap.set(dateKey, (dailyLoadMap.get(dateKey) ?? 0) + load);
      const list = activitiesByDate.get(dateKey) ?? [];
      list.push(row);
      activitiesByDate.set(dateKey, list);
    }

    const wellnessByDate = new Map(wellnessRows.map((w) => [w.date, w]));
    const allDates = [
      ...Array.from(dailyLoadMap.keys()),
      ...wellnessRows.map((w) => w.date),
      todayDate,
    ].sort();

    const minDate = allDates[0];
    const maxDate = allDates[allDates.length - 1] > todayDate
      ? allDates[allDates.length - 1]
      : todayDate;

    const pmcSeries: PmcDay[] = computePmcSeries(
      Array.from(dailyLoadMap.entries()).map(([date, load]) => ({
        date,
        load,
      })),
      { startDate: minDate, endDate: maxDate },
    );

    const pmcByDate = new Map(pmcSeries.map((day) => [day.date, day]));

    // Hitung recovery_hours_eod dan readiness harian secara berurutan
    const rhrHistoryWindow: number[] = [];
    let carryingRecoveryHours = 0;

    const upsertRows: Array<typeof dailyWellness.$inferInsert> = [];

    for (const pmcDay of pmcSeries) {
      const existingWellness = wellnessByDate.get(pmcDay.date);
      const dayActivities = activitiesByDate.get(pmcDay.date) ?? [];

      // Peluruhan 24 jam dari hari sebelumnya + modulasi sleep hari ini bila ada
      if (carryingRecoveryHours > 0) {
        let modulated = carryingRecoveryHours;
        if (existingWellness?.sleepScore !== null && existingWellness?.sleepScore !== undefined) {
          if (existingWellness.sleepScore >= 80) {
            modulated *= 0.9;
          } else if (existingWellness.sleepScore < 60) {
            modulated = Math.min(72, modulated * 1.15);
          }
        }
        carryingRecoveryHours = Math.max(0, modulated - 24);
      }

      // Tambahkan recovery dari aktivitas pada hari ini
      for (const act of dayActivities) {
        const load = Number(act.rtss ?? act.hrtss ?? 0);
        const zs = act.zoneSeconds ?? { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
        const z4PlusZ5Min = (zs.z4 + zs.z5) / 60;
        const drift =
          act.hrDriftPct !== null && act.hrDriftPct !== undefined
            ? Number(act.hrDriftPct)
            : null;

        const sessionRecovery = computeRecoveryHours({
          load,
          z4PlusZ5Min,
          hrDriftPct: drift,
        });

        // Estimasi peluruhan sisa jam di hari yang sama menuju 23:59 UTC
        const actHour =
          act.startedAt.getUTCHours() + act.startedAt.getUTCMinutes() / 60;
        const hoursUntilEod = Math.max(0, 24 - actHour);
        const decayedToday = Math.max(0, sessionRecovery - hoursUntilEod);
        carryingRecoveryHours = Math.min(
          72,
          Math.max(carryingRecoveryHours, decayedToday),
        );
      }

      if (existingWellness?.rhr && existingWellness.rhr > 0) {
        rhrHistoryWindow.push(existingWellness.rhr);
        if (rhrHistoryWindow.length > 14) {
          rhrHistoryWindow.shift();
        }
      }

      const readiness = computeReadiness({
        tsb: pmcDay.tsb,
        sleepScore: existingWellness?.sleepScore ?? null,
        rhrToday: existingWellness?.rhr ?? null,
        rhr14DayHistory: rhrHistoryWindow,
        currentRecoveryHours: carryingRecoveryHours,
      });

      upsertRows.push({
        userId,
        date: pmcDay.date,
        sleepScore: existingWellness?.sleepScore ?? null,
        sleepSec: existingWellness?.sleepSec ?? null,
        rhr: existingWellness?.rhr ?? null,
        vo2max: existingWellness?.vo2max ?? null,
        hrvRmssd: existingWellness?.hrvRmssd ?? null,
        dailyLoad: pmcDay.dailyLoad.toFixed(2),
        ctl: pmcDay.ctl.toFixed(2),
        atl: pmcDay.atl.toFixed(2),
        tsb: pmcDay.tsb.toFixed(2),
        readinessScore: Math.round(readiness.score),
        readinessStatus: readiness.status,
        recoveryHoursEod: (Math.round(carryingRecoveryHours * 10) / 10).toFixed(1),
      });
    }

    for (let i = 0; i < upsertRows.length; i += BATCH_UPSERT_SIZE) {
      const chunk = upsertRows.slice(i, i + BATCH_UPSERT_SIZE);
      await db
        .insert(dailyWellness)
        .values(chunk)
        .onConflictDoUpdate({
          target: [dailyWellness.userId, dailyWellness.date],
          set: {
            dailyLoad: sql`excluded.daily_load`,
            ctl: sql`excluded.ctl`,
            atl: sql`excluded.atl`,
            tsb: sql`excluded.tsb`,
            readinessScore: sql`excluded.readiness_score`,
            readinessStatus: sql`excluded.readiness_status`,
            recoveryHoursEod: sql`excluded.recovery_hours_eod`,
          },
        });
    }

    // Evaluasi ulang Impact Engine untuk aktivitas target (atau semua jika targetActivityIds undefined)
    const shouldUpdateAll = targetActivityIds === undefined;
    const targetSet = new Set(targetActivityIds ?? []);
    const actsToUpdate = activityRows.filter(
      (a) => shouldUpdateAll || targetSet.has(a.id),
    );

    if (actsToUpdate.length === 0) {
      return;
    }

    const plannedIds = Array.from(
      new Set(
        actsToUpdate
          .map((a) => a.plannedSessionId)
          .filter((id): id is string => Boolean(id)),
      ),
    );

    const plannedMap = new Map<string, PlannedSessionTarget>();
    if (plannedIds.length > 0) {
      const plannedRows = await db
        .select()
        .from(plannedSessions)
        .where(inArray(plannedSessions.id, plannedIds));
      for (const ps of plannedRows) {
        plannedMap.set(ps.id, {
          sessionType: ps.sessionType as PlannedSessionTarget['sessionType'],
          title: ps.title,
          targetDistanceM: ps.targetDistanceM,
          targetDurationSec: ps.targetDurationSec,
          targetLoad: ps.targetLoad !== null ? Number(ps.targetLoad) : null,
        });
      }
    }

    for (const act of actsToUpdate) {
      const dateKey = act.startedAt.toISOString().slice(0, 10);
      const pmcDay = pmcByDate.get(dateKey);
      const atlBefore = pmcDay?.atlBefore ?? 0;
      const load = Number(act.rtss ?? act.hrtss ?? 0);
      const zs = act.zoneSeconds ?? { z1: 0, z2: 0, z3: 0, z4: 0, z5: 0 };
      const hrDriftPct =
        act.hrDriftPct !== null && act.hrDriftPct !== undefined
          ? Number(act.hrDriftPct)
          : null;
      const recoveryHours = computeRecoveryHours({
        load,
        z4PlusZ5Min: (zs.z4 + zs.z5) / 60,
        hrDriftPct,
      });

      const impact = this.impactService.evaluate({
        load,
        atlBefore,
        movingSec: act.movingSec,
        distanceM: act.distanceM,
        zoneSeconds: zs,
        hrDriftPct,
        driftStartKm:
          driftStartKmByActivityId?.get(act.id) ??
          act.impactAnalysis?.drift_annotation?.km_mark ??
          null,
        recoveryHours,
        isEstimated: act.isEstimated,
        appMode: appMode,
        matchStatus: act.matchStatus as 'unlinked' | 'linked' | 'extra',
        plannedSession: act.plannedSessionId
          ? plannedMap.get(act.plannedSessionId) ?? null
          : null,
      });

      await db
        .update(activities)
        .set({
          impactAnalysis: impact,
          updatedAt: new Date(),
        })
        .where(eq(activities.id, act.id));
    }
  }

  async runRecalculationJob(userId: string, jobId: string): Promise<void> {
    const db = this.databaseService.db;
    try {
      const userActivities = await db
        .select()
        .from(activities)
        .where(eq(activities.userId, userId))
        .orderBy(asc(activities.startedAt));

      await db
        .update(syncJobs)
        .set({
          status: 'running',
          totalItems: userActivities.length,
          processedItems: 0,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, jobId));

      const config = await this.loadUserMetricsConfig(userId);

      // Reset PB agar dibangun ulang secara deterministik sesuai metrik terbaru
      await db.delete(personalBests).where(eq(personalBests.userId, userId));

      let processed = 0;
      const driftStartKmByActivityId = new Map<string, number | null>();
      for (const act of userActivities) {
        const columnar = act.streamR2Key
          ? await this.streamStorage.getStream(act.streamR2Key)
          : null;

        const payload = this.reconstructRawPayload(act, columnar);
        const metrics = analyzeActivityMetrics(payload, config);
        driftStartKmByActivityId.set(act.id, metrics.driftStartKm);

        await db
          .update(activities)
          .set({
            avgPaceSec: metrics.avgPaceSec,
            gapSec: metrics.gapSec,
            ngpSec: metrics.ngpSec,
            avgHr: metrics.avgHr !== null ? Math.round(metrics.avgHr) : null,
            maxHr: metrics.maxHr !== null ? Math.round(metrics.maxHr) : null,
            elevGainM: metrics.elevGainM,
            avgCadence:
              metrics.avgCadence !== null
                ? Math.round(metrics.avgCadence)
                : null,
            rtss: metrics.rtss.toFixed(2),
            hrtss: metrics.hrtss !== null ? metrics.hrtss.toFixed(2) : null,
            hrDriftPct:
              metrics.hrDriftPct !== null
                ? metrics.hrDriftPct.toFixed(2)
                : null,
            efficiencyFactor:
              metrics.efficiencyFactor !== null
                ? metrics.efficiencyFactor.toFixed(4)
                : null,
            zoneSeconds: metrics.zoneSeconds,
            streamPreview:
              metrics.streamPreview.sampleCount > 0
                ? metrics.streamPreview
                : act.streamPreview,
            isEstimated: metrics.isEstimated,
            updatedAt: new Date(),
          })
          .where(eq(activities.id, act.id));

        await this.upsertDetectedPbs(
          userId,
          act.id,
          act.startedAt,
          metrics.detectedPbs,
        );

        processed += 1;
        if (processed % 10 === 0 || processed === userActivities.length) {
          await db
            .update(syncJobs)
            .set({ processedItems: processed, updatedAt: new Date() })
            .where(eq(syncJobs.id, jobId));
        }
      }

      await this.recomputeUserDailyWellnessAndImpacts(
        userId,
        undefined,
        driftStartKmByActivityId,
      );

      await db
        .update(syncJobs)
        .set({
          status: 'done',
          totalItems: userActivities.length,
          processedItems: processed,
          errorMessage: null,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, jobId));
    } catch (error) {
      this.logger.error(
        `Recalculation job ${jobId} gagal: ${(error as Error).message}`,
      );
      await db
        .update(syncJobs)
        .set({
          status: 'failed',
          errorMessage: (error as Error).message,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, jobId));
    }
  }

  private reconstructRawPayload(
    act: typeof activities.$inferSelect,
    columnar: ColumnarStreamFile | null,
  ): RawActivityPayload {
    const streams: RawStreams = columnar
      ? {
          time: columnar.time,
          latlng: columnar.time.map((_, idx) => {
            const lat = columnar.lat[idx];
            const lng = columnar.lng[idx];
            return lat !== null && lng !== null ? [lat, lng] : null;
          }),
          altitude: columnar.alt,
          velocity: columnar.paceSec.map((p) =>
            p !== null && p > 0 ? 1000 / p : 0,
          ),
          heartrate: columnar.hr,
          cadence: columnar.cadence,
        }
      : { time: [] };

    return {
      externalId: act.externalId,
      source: act.externalSource as RawActivityPayload['source'],
      startedAt: act.startedAt,
      elapsedSec: act.elapsedSec,
      movingSec: act.movingSec,
      distanceM: act.distanceM,
      elevationGainM: act.elevGainM,
      avgHr: act.avgHr,
      maxHr: act.maxHr,
      avgCadence: act.avgCadence,
      sportType: 'Run',
      hasHeartRate:
        !act.isEstimated ||
        (columnar?.hr.some((v) => v !== null && v > 0) ?? false),
      laps: [],
      streams,
    };
  }
}
