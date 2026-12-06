import { Inject, Injectable, Optional } from '@nestjs/common';
import { eq } from 'drizzle-orm';
import { runInBackground } from '../../common/runtime/background.util';
import { DatabaseService } from '../../database/database.service';
import {
  HomeTilePrefs,
  activities,
  dailyWellness,
  gears,
  pausePeriods,
  personalBests,
  plannedSessions,
  syncJobs,
  trainingBlocks,
  userTrainingSettings,
  users,
} from '../../database/schema';
import {
  STREAM_STORAGE,
  StreamStorage,
} from '../integrations/storage/stream-storage.interface';
import { ZoneModel, resolveZoneBoundaries } from '../metrics/engine';
import { MetricsService } from '../metrics/metrics.service';

export interface UpdateProfileSettingsInput {
  zoneModel?: ZoneModel;
  thresholdPaceSec?: number | null;
  lthr?: number | null;
  hrMax?: number | null;
  vdot?: number | null;
  targetRaceDistanceM?: number | null;
  targetRaceTimeSec?: number | null;
  weeklyTargetDistanceM?: number | null;
  theme?: 'dark' | 'light';
  homeTilePrefs?: HomeTilePrefs | null;
}

@Injectable()
export class ProfileService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(MetricsService) private readonly metricsService: MetricsService,
    @Optional()
    @Inject(STREAM_STORAGE)
    private readonly streamStorage?: StreamStorage,
  ) {}

  async getSettings(userId: string) {
    const db = this.databaseService.db;

    let [row] = await db
      .select()
      .from(userTrainingSettings)
      .where(eq(userTrainingSettings.userId, userId))
      .limit(1);

    if (!row) {
      await db
        .insert(userTrainingSettings)
        .values({
          userId,
          zoneModel: 'threshold_pace',
          theme: 'dark',
        })
        .onConflictDoNothing();

      [row] = await db
        .select()
        .from(userTrainingSettings)
        .where(eq(userTrainingSettings.userId, userId))
        .limit(1);
    }

    const config = await this.metricsService.loadUserMetricsConfig(userId);
    const resolvedZones = resolveZoneBoundaries(config);

    return {
      settings: this.formatSettingsRow(row),
      resolvedZones,
    };
  }

  async updateSettings(userId: string, input: UpdateProfileSettingsInput) {
    const db = this.databaseService.db;

    const currentState = await this.getSettings(userId);
    const prev = currentState.settings;

    const nextZoneModel = input.zoneModel ?? prev.zoneModel;
    const nextThresholdPaceSec =
      input.thresholdPaceSec !== undefined
        ? this.toIntOrNull(input.thresholdPaceSec)
        : prev.thresholdPaceSec;
    const nextLthr =
      input.lthr !== undefined ? this.toIntOrNull(input.lthr) : prev.lthr;
    const nextHrMax =
      input.hrMax !== undefined ? this.toIntOrNull(input.hrMax) : prev.hrMax;
    const nextVdot = input.vdot !== undefined ? input.vdot : prev.vdot;
    const nextTargetRaceDistanceM =
      input.targetRaceDistanceM !== undefined
        ? this.toIntOrNull(input.targetRaceDistanceM)
        : prev.targetRaceDistanceM;
    const nextTargetRaceTimeSec =
      input.targetRaceTimeSec !== undefined
        ? this.toIntOrNull(input.targetRaceTimeSec)
        : prev.targetRaceTimeSec;
    const nextWeeklyTargetDistanceM =
      input.weeklyTargetDistanceM !== undefined
        ? this.toIntOrNull(input.weeklyTargetDistanceM)
        : prev.weeklyTargetDistanceM;
    const nextTheme = input.theme ?? prev.theme;
    const nextHomeTilePrefs =
      input.homeTilePrefs !== undefined
        ? input.homeTilePrefs
        : prev.homeTilePrefs;

    const zoneFieldsChanged =
      nextZoneModel !== prev.zoneModel ||
      nextThresholdPaceSec !== prev.thresholdPaceSec ||
      nextLthr !== prev.lthr ||
      nextHrMax !== prev.hrMax ||
      nextVdot !== prev.vdot ||
      nextTargetRaceDistanceM !== prev.targetRaceDistanceM ||
      nextTargetRaceTimeSec !== prev.targetRaceTimeSec;

    const [updated] = await db
      .update(userTrainingSettings)
      .set({
        zoneModel: nextZoneModel,
        thresholdPaceSec: nextThresholdPaceSec,
        lthr: nextLthr,
        hrMax: nextHrMax,
        vdot:
          nextVdot !== null && nextVdot !== undefined
            ? Number(nextVdot).toFixed(2)
            : null,
        targetRaceDistanceM: nextTargetRaceDistanceM,
        targetRaceTimeSec: nextTargetRaceTimeSec,
        weeklyTargetDistanceM: nextWeeklyTargetDistanceM,
        theme: nextTheme,
        homeTilePrefs: nextHomeTilePrefs ?? null,
        updatedAt: new Date(),
      })
      .where(eq(userTrainingSettings.userId, userId))
      .returning();

    let recalculationJobId: string | null = null;
    if (zoneFieldsChanged) {
      const [job] = await db
        .insert(syncJobs)
        .values({
          userId,
          type: 'recalculate',
          status: 'queued',
          totalItems: 0,
          processedItems: 0,
        })
        .returning({ id: syncJobs.id });

      if (job?.id) {
        recalculationJobId = job.id;
        runInBackground(this.metricsService.runRecalculationJob(userId, job.id));
      }
    }

    const updatedConfig = await this.metricsService.loadUserMetricsConfig(userId);
    const resolvedZones = resolveZoneBoundaries(updatedConfig);

    return {
      settings: this.formatSettingsRow(updated),
      resolvedZones,
      recalculationJobId,
    };
  }

  async exportUserData(userId: string) {
    const db = this.databaseService.db;
    const [
      userRows,
      settingsRows,
      activityRows,
      pbRows,
      wellnessRows,
      blockRows,
      sessionRows,
      pauseRows,
      gearRows,
    ] = await Promise.all([
      db
        .select({
          id: users.id,
          email: users.email,
          name: users.name,
          createdAt: users.createdAt,
        })
        .from(users)
        .where(eq(users.id, userId))
        .limit(1),
      db
        .select()
        .from(userTrainingSettings)
        .where(eq(userTrainingSettings.userId, userId))
        .limit(1),
      db.select().from(activities).where(eq(activities.userId, userId)),
      db.select().from(personalBests).where(eq(personalBests.userId, userId)),
      db.select().from(dailyWellness).where(eq(dailyWellness.userId, userId)),
      db
        .select()
        .from(trainingBlocks)
        .where(eq(trainingBlocks.userId, userId)),
      db
        .select()
        .from(plannedSessions)
        .where(eq(plannedSessions.userId, userId)),
      db.select().from(pausePeriods).where(eq(pausePeriods.userId, userId)),
      db.select().from(gears).where(eq(gears.userId, userId)),
    ]);

    return {
      exportedAt: new Date().toISOString(),
      user: userRows[0] ?? null,
      trainingSettings: settingsRows[0] ?? null,
      activities: activityRows,
      personalBests: pbRows,
      dailyWellness: wellnessRows,
      trainingBlocks: blockRows,
      plannedSessions: sessionRows,
      pausePeriods: pauseRows,
      gears: gearRows,
    };
  }

  async deleteAccount(userId: string) {
    const db = this.databaseService.db;

    const streamRows = await db
      .select({ streamR2Key: activities.streamR2Key })
      .from(activities)
      .where(eq(activities.userId, userId));

    await db.delete(users).where(eq(users.id, userId));

    if (this.streamStorage) {
      for (const row of streamRows) {
        if (row.streamR2Key) {
          await this.streamStorage
            .deleteStream(row.streamR2Key)
            .catch(() => undefined);
        }
      }
    }

    return {
      deleted: true,
      deletedStreamsCount: streamRows.filter((r) => r.streamR2Key !== null)
        .length,
    };
  }

  private formatSettingsRow(row: typeof userTrainingSettings.$inferSelect) {
    return {
      userId: row.userId,
      zoneModel: row.zoneModel as ZoneModel,
      thresholdPaceSec: row.thresholdPaceSec,
      lthr: row.lthr,
      hrMax: row.hrMax,
      vdot:
        row.vdot !== null && row.vdot !== undefined ? Number(row.vdot) : null,
      targetRaceDistanceM: row.targetRaceDistanceM,
      targetRaceTimeSec: row.targetRaceTimeSec,
      weeklyTargetDistanceM: row.weeklyTargetDistanceM ?? null,
      theme: row.theme as 'dark' | 'light',
      homeTilePrefs: row.homeTilePrefs,
      updatedAt: row.updatedAt,
    };
  }

  private toIntOrNull(value: number | null | undefined): number | null {
    return typeof value === 'number' && Number.isFinite(value)
      ? Math.round(value)
      : null;
  }
}
