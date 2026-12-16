import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { and, asc, desc, eq, gt, gte, inArray, ne, sql } from 'drizzle-orm';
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
import {
  STREAM_STORAGE,
  StreamStorage,
} from '../integrations/storage/stream-storage.interface';
import {
  HrZoneKey,
  ZoneKey,
  buildLttbStreamPreview,
  resolveRunTypeAndTitle,
  resolveZoneBoundaries,
} from '../metrics/engine';
import { MetricsService } from '../metrics/metrics.service';

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

const COMPACT_PACE_ZONE_LABELS: Record<ZoneKey, string> = {
  z1: 'Pemulihan',
  z2: 'Aerobik',
  z3: 'Tempo',
  z4: 'Threshold',
  z5: 'VO2 Max',
};

const COMPACT_HR_ZONE_LABELS: Record<HrZoneKey, string> = {
  z1: 'Pemulihan',
  z2: 'Aerobik',
  z3: 'Tempo',
  z4: 'Sub-Threshold',
  z5: 'VO2 Max',
  z5a: 'Super-Threshold',
  z5b: 'VO2 Max',
  z5c: 'Anaerobik',
};

function formatWibDate(date: Date): string {
  return new Date(date.getTime() + 7 * 3_600_000).toISOString().slice(0, 10);
}

@Injectable()
export class ActivitiesService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(STREAM_STORAGE) private readonly streamStorage: StreamStorage,
    @Inject(MetricsService) private readonly metricsService: MetricsService,
  ) {}

  private assertUuid(id: string): void {
    if (!UUID_REGEX.test(id)) {
      throw new BadRequestException('Format ID aktivitas harus UUID valid.');
    }
  }

  private async getAvgRunDistance30dM(userId: string): Promise<number | null> {
    const db = this.databaseService.db;
    const thirtyDaysAgo = new Date(Date.now() - 30 * 86_400_000);
    const recent30d = await db
      .select({ distanceM: activities.distanceM })
      .from(activities)
      .where(
        and(
          eq(activities.userId, userId),
          gte(activities.startedAt, thirtyDaysAgo),
          ne(activities.sportType, 'Strength'),
        ),
      );
    const valid = recent30d
      .map((r) => r.distanceM)
      .filter((d) => typeof d === 'number' && Number.isFinite(d) && d > 0);
    if (valid.length === 0) {
      return null;
    }
    return valid.reduce((sum, d) => sum + d, 0) / valid.length;
  }

  async listActivities(
    userId: string,
    pagination: { limit: number; offset: number },
  ) {
    const db = this.databaseService.db;
    const limit = Math.min(100, Math.max(1, pagination.limit));
    const offset = Math.max(0, pagination.offset);

    const rows = await db
      .select({
        id: activities.id,
        externalSource: activities.externalSource,
        externalId: activities.externalId,
        sportType: activities.sportType,
        storedTitle: activities.title,
        startedAt: activities.startedAt,
        distanceM: activities.distanceM,
        elapsedSec: activities.elapsedSec,
        movingSec: activities.movingSec,
        avgPaceSec: activities.avgPaceSec,
        gapSec: activities.gapSec,
        ngpSec: activities.ngpSec,
        avgHr: activities.avgHr,
        maxHr: activities.maxHr,
        elevGainM: activities.elevGainM,
        avgCadence: activities.avgCadence,
        rtss: activities.rtss,
        hrtss: activities.hrtss,
        hrDriftPct: activities.hrDriftPct,
        efficiencyFactor: activities.efficiencyFactor,
        zoneSeconds: activities.zoneSeconds,
        impactAnalysis: activities.impactAnalysis,
        isEstimated: activities.isEstimated,
        matchStatus: activities.matchStatus,
        plannedSessionId: activities.plannedSessionId,
        streamR2Key: activities.streamR2Key,
        createdAt: activities.createdAt,
      })
      .from(activities)
      .where(eq(activities.userId, userId))
      .orderBy(desc(activities.startedAt))
      .limit(limit)
      .offset(offset);

    const activityIds = rows.map((r) => r.id);
    const plannedSessionIds = Array.from(
      new Set(
        rows
          .map((r) => r.plannedSessionId)
          .filter((id): id is string => Boolean(id)),
      ),
    );

    const [pbRows, lapRows, plannedRows, avgRunDistance30dM] = await Promise.all([
      activityIds.length > 0
        ? db
            .select({
              activityId: personalBests.activityId,
              distanceBucket: personalBests.distanceBucket,
            })
            .from(personalBests)
            .where(
              and(
                eq(personalBests.userId, userId),
                inArray(personalBests.activityId, activityIds),
              ),
            )
        : Promise.resolve([]),
      activityIds.length > 0
        ? db
            .select({
              activityId: activityLaps.activityId,
              avgPaceSec: activityLaps.avgPaceSec,
            })
            .from(activityLaps)
            .where(inArray(activityLaps.activityId, activityIds))
            .orderBy(asc(activityLaps.lapIndex))
        : Promise.resolve([]),
      plannedSessionIds.length > 0
        ? db
            .select({
              id: plannedSessions.id,
              sessionType: plannedSessions.sessionType,
              title: plannedSessions.title,
            })
            .from(plannedSessions)
            .where(inArray(plannedSessions.id, plannedSessionIds))
        : Promise.resolve([]),
      this.getAvgRunDistance30dM(userId),
    ]);

    const pbByActivityId = new Map<string, string[]>();
    for (const pb of pbRows) {
      const list = pbByActivityId.get(pb.activityId) ?? [];
      list.push(pb.distanceBucket);
      pbByActivityId.set(pb.activityId, list);
    }

    const lapPacesByActivityId = new Map<string, Array<number | null>>();
    for (const lap of lapRows) {
      const list = lapPacesByActivityId.get(lap.activityId) ?? [];
      list.push(lap.avgPaceSec);
      lapPacesByActivityId.set(lap.activityId, list);
    }

    const plannedById = new Map(plannedRows.map((p) => [p.id, p]));

    const items = rows.map((row) => {
      const rtssVal = row.rtss !== null ? Number(row.rtss) : null;
      const linkedSession = row.plannedSessionId
        ? plannedById.get(row.plannedSessionId)
        : undefined;
      const resolved = resolveRunTypeAndTitle({
        sportType: row.sportType,
        matchStatus: row.matchStatus,
        plannedSessionType: linkedSession?.sessionType ?? null,
        plannedSessionTitle: linkedSession?.title ?? null,
        storedTitle: row.storedTitle ?? null,
        distanceM: row.distanceM,
        movingSec: row.movingSec,
        rtss: rtssVal,
        zoneSeconds: row.zoneSeconds,
        lapAvgPacesSec: lapPacesByActivityId.get(row.id) ?? [],
        avgRunDistance30dM,
      });
      const { storedTitle: _storedTitle, plannedSessionId: _pid, ...rest } = row;
      return {
        ...rest,
        title: resolved.title,
        runTypeLabel: resolved.runTypeLabel,
        rtss: rtssVal,
        hrtss: row.hrtss !== null ? Number(row.hrtss) : null,
        hrDriftPct: row.hrDriftPct !== null ? Number(row.hrDriftPct) : null,
        efficiencyFactor:
          row.efficiencyFactor !== null ? Number(row.efficiencyFactor) : null,
        pbBadges: pbByActivityId.get(row.id) ?? [],
      };
    });

    const [countRow] = await db
      .select({ total: sql<number>`count(*)::int` })
      .from(activities)
      .where(eq(activities.userId, userId));

    return {
      items,
      total: countRow?.total ?? 0,
      limit,
      offset,
    };
  }

  async getActivityDetail(userId: string, activityId: string) {
    this.assertUuid(activityId);
    const db = this.databaseService.db;

    const [activity] = await db
      .select()
      .from(activities)
      .where(and(eq(activities.id, activityId), eq(activities.userId, userId)))
      .limit(1);

    if (!activity) {
      throw new NotFoundException('Aktivitas tidak ditemukan.');
    }

    const [laps, pbRows, gearRows, config, plannedRow, avgRunDistance30dM, appMode] =
      await Promise.all([
        db
          .select()
          .from(activityLaps)
          .where(eq(activityLaps.activityId, activityId))
          .orderBy(asc(activityLaps.lapIndex)),
        db
          .select({
            distanceBucket: personalBests.distanceBucket,
            elapsedSec: personalBests.elapsedSec,
          })
          .from(personalBests)
          .where(
            and(
              eq(personalBests.userId, userId),
              eq(personalBests.activityId, activityId),
            ),
          ),
        db
          .select({
            id: gears.id,
            type: gears.type,
            name: gears.name,
            brand: gears.brand,
            totalDistanceM: gears.totalDistanceM,
            maxDistanceM: gears.maxDistanceM,
          })
          .from(activityGears)
          .innerJoin(gears, eq(activityGears.gearId, gears.id))
          .where(eq(activityGears.activityId, activityId)),
        this.metricsService.loadUserMetricsConfig(userId),
        activity.plannedSessionId
          ? db
              .select()
              .from(plannedSessions)
              .where(eq(plannedSessions.id, activity.plannedSessionId))
              .limit(1)
          : Promise.resolve([]),
        this.getAvgRunDistance30dM(userId),
        this.metricsService.resolveAppMode
          ? this.metricsService.resolveAppMode(userId)
          : Promise.resolve('free' as const),
      ]);

    const boundaries = resolveZoneBoundaries(config);
    const ngpMps =
      activity.ngpSec && activity.ngpSec > 0 ? 1000 / activity.ngpSec : null;
    const intensityFactor =
      ngpMps !== null && boundaries.thresholdVelocityMps > 0
        ? Math.round((ngpMps / boundaries.thresholdVelocityMps) * 100) / 100
        : null;

    const rtssVal = activity.rtss !== null ? Number(activity.rtss) : null;
    const resolved = resolveRunTypeAndTitle({
      sportType: activity.sportType,
      matchStatus: activity.matchStatus,
      plannedSessionType: plannedRow[0]?.sessionType ?? null,
      plannedSessionTitle: plannedRow[0]?.title ?? null,
      storedTitle: activity.title ?? null,
      distanceM: activity.distanceM,
      movingSec: activity.movingSec,
      rtss: rtssVal,
      zoneSeconds: activity.zoneSeconds,
      lapAvgPacesSec: laps.map((l) => l.avgPaceSec),
      avgRunDistance30dM,
    });

    let nextPlannedSession: {
      id: string;
      scheduledDate: string;
      title: string;
      sessionType: string;
      targetDistanceM: number | null;
      targetDurationSec: number | null;
    } | null = null;

    if (appMode === 'training') {
      const [activeBlock] = await db
        .select({ id: trainingBlocks.id })
        .from(trainingBlocks)
        .where(
          and(
            eq(trainingBlocks.userId, userId),
            eq(trainingBlocks.status, 'active'),
          ),
        )
        .limit(1);

      if (activeBlock) {
        const todayWibDate = formatWibDate(new Date());
        const activityWibDate = formatWibDate(activity.startedAt);
        const dateFilter =
          activityWibDate >= todayWibDate
            ? gt(plannedSessions.scheduledDate, activityWibDate)
            : gte(plannedSessions.scheduledDate, todayWibDate);

        const upcoming = await db
          .select({
            id: plannedSessions.id,
            scheduledDate: plannedSessions.scheduledDate,
            title: plannedSessions.title,
            sessionType: plannedSessions.sessionType,
            targetDistanceM: plannedSessions.targetDistanceM,
            targetDurationSec: plannedSessions.targetDurationSec,
          })
          .from(plannedSessions)
          .where(
            and(
              eq(plannedSessions.blockId, activeBlock.id),
              eq(plannedSessions.status, 'scheduled'),
              dateFilter,
            ),
          )
          .orderBy(asc(plannedSessions.scheduledDate))
          .limit(2);

        const picked = upcoming.find(
          (s) => s.id !== activity.plannedSessionId,
        );
        if (picked) {
          nextPlannedSession = picked;
        }
      }
    }

    return {
      id: activity.id,
      externalSource: activity.externalSource,
      externalId: activity.externalId,
      title: resolved.title,
      runTypeLabel: resolved.runTypeLabel,
      startedAt: activity.startedAt,
      distanceM: activity.distanceM,
      elapsedSec: activity.elapsedSec,
      movingSec: activity.movingSec,
      avgPaceSec: activity.avgPaceSec,
      gapSec: activity.gapSec,
      ngpSec: activity.ngpSec,
      intensityFactor,
      avgHr: activity.avgHr,
      maxHr: activity.maxHr,
      elevGainM: activity.elevGainM,
      avgCadence: activity.avgCadence,
      rtss: rtssVal,
      hrtss: activity.hrtss !== null ? Number(activity.hrtss) : null,
      hrDriftPct:
        activity.hrDriftPct !== null ? Number(activity.hrDriftPct) : null,
      efficiencyFactor:
        activity.efficiencyFactor !== null
          ? Number(activity.efficiencyFactor)
          : null,
      zoneSeconds: activity.zoneSeconds,
      zoneBoundaries: {
        model: boundaries.model,
        hrMethod: boundaries.hrMethod,
        lthr: boundaries.lthr,
        thresholdPaceSec: boundaries.thresholdPaceSec,
        hrZones: boundaries.hrZones.map((z) => ({
          zone: z.zone,
          label: COMPACT_HR_ZONE_LABELS[z.zone] ?? z.label,
          minHr: z.minHr,
          maxHr: z.maxHr,
        })),
        paceZones: boundaries.paceZones.map((z) => ({
          zone: z.zone,
          label: COMPACT_PACE_ZONE_LABELS[z.zone] ?? z.label,
          minPaceSecPerKm: z.minPaceSecPerKm,
          maxPaceSecPerKm: z.maxPaceSecPerKm,
        })),
      },
      impactAnalysis: activity.impactAnalysis,
      isEstimated: activity.isEstimated,
      matchStatus: activity.matchStatus,
      plannedSession: plannedRow[0] ?? null,
      nextPlannedSession,
      notes: activity.notes,
      pbBadges: pbRows.map((p) => p.distanceBucket),
      laps,
      gears: gearRows,
      createdAt: activity.createdAt,
      updatedAt: activity.updatedAt,
    };
  }

  async getActivityStreams(
    userId: string,
    activityId: string,
    resolution: 'mobile' | 'full',
  ) {
    this.assertUuid(activityId);
    const db = this.databaseService.db;

    const [activity] = await db
      .select({
        id: activities.id,
        streamR2Key: activities.streamR2Key,
        streamPreview: activities.streamPreview,
      })
      .from(activities)
      .where(and(eq(activities.id, activityId), eq(activities.userId, userId)))
      .limit(1);

    if (!activity) {
      throw new NotFoundException('Aktivitas tidak ditemukan.');
    }

    if (resolution === 'mobile') {
      if (activity.streamPreview) {
        return {
          resolution: 'mobile',
          stream: activity.streamPreview,
        };
      }
      if (activity.streamR2Key) {
        const full = await this.streamStorage.getStream(activity.streamR2Key);
        if (full) {
          return {
            resolution: 'mobile',
            stream: buildLttbStreamPreview(full, 450),
          };
        }
      }
      return {
        resolution: 'mobile',
        stream: {
          sampleCount: 0,
          timeSec: [],
          paceSec: [],
          hr: [],
          altM: [],
          lat: [],
          lng: [],
        },
      };
    }

    if (!activity.streamR2Key) {
      throw new NotFoundException('Stream resolusi penuh tidak tersedia.');
    }

    const fullStream = await this.streamStorage.getStream(activity.streamR2Key);
    if (!fullStream) {
      throw new NotFoundException('File stream tidak ditemukan di penyimpanan.');
    }

    return {
      resolution: 'full',
      stream: fullStream,
    };
  }

  async updateActivity(
    userId: string,
    activityId: string,
    input: { title?: string | null; notes?: string | null; gearIds?: string[] },
  ) {
    this.assertUuid(activityId);
    const db = this.databaseService.db;

    const [activity] = await db
      .select({
        id: activities.id,
        distanceM: activities.distanceM,
        notes: activities.notes,
      })
      .from(activities)
      .where(and(eq(activities.id, activityId), eq(activities.userId, userId)))
      .limit(1);

    if (!activity) {
      throw new NotFoundException('Aktivitas tidak ditemukan.');
    }

    const activityPatch: {
      title?: string | null;
      notes?: string | null;
      updatedAt: Date;
    } = { updatedAt: new Date() };
    if (input.title !== undefined) {
      activityPatch.title = input.title;
    }
    if (input.notes !== undefined) {
      activityPatch.notes = input.notes;
    }

    if (input.gearIds !== undefined) {
      const uniqueGearIds = Array.from(new Set(input.gearIds));
      if (uniqueGearIds.length > 0) {
        const ownedGears = await db
          .select({ id: gears.id })
          .from(gears)
          .where(and(eq(gears.userId, userId), inArray(gears.id, uniqueGearIds)));

        if (ownedGears.length !== uniqueGearIds.length) {
          throw new BadRequestException(
            'Satu atau lebih gear tidak ditemukan atau bukan milik Anda.',
          );
        }
      }

      const existingLinks = await db
        .select({ gearId: activityGears.gearId })
        .from(activityGears)
        .where(eq(activityGears.activityId, activityId));

      const prevSet = new Set(existingLinks.map((l) => l.gearId));
      const nextSet = new Set(uniqueGearIds);

      const addedGearIds = uniqueGearIds.filter((id) => !prevSet.has(id));
      const removedGearIds = Array.from(prevSet).filter(
        (id) => !nextSet.has(id),
      );

      await db.transaction(async (tx) => {
        await tx
          .delete(activityGears)
          .where(eq(activityGears.activityId, activityId));

        if (uniqueGearIds.length > 0) {
          await tx.insert(activityGears).values(
            uniqueGearIds.map((gearId) => ({
              activityId,
              gearId,
            })),
          );
        }

        if (addedGearIds.length > 0 && activity.distanceM > 0) {
          await tx
            .update(gears)
            .set({
              totalDistanceM: sql`${gears.totalDistanceM} + ${activity.distanceM}`,
            })
            .where(inArray(gears.id, addedGearIds));
        }

        if (removedGearIds.length > 0 && activity.distanceM > 0) {
          await tx
            .update(gears)
            .set({
              totalDistanceM: sql`GREATEST(0, ${gears.totalDistanceM} - ${activity.distanceM})`,
            })
            .where(inArray(gears.id, removedGearIds));
        }

        await tx
          .update(activities)
          .set(activityPatch)
          .where(eq(activities.id, activityId));
      });
    } else if (input.title !== undefined || input.notes !== undefined) {
      await db
        .update(activities)
        .set(activityPatch)
        .where(eq(activities.id, activityId));
    }

    return this.getActivityDetail(userId, activityId);
  }
}
