import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { and, asc, desc, eq, inArray, sql } from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  activityGears,
  activityLaps,
  gears,
  personalBests,
  plannedSessions,
} from '../../database/schema';
import {
  STREAM_STORAGE,
  StreamStorage,
} from '../integrations/storage/stream-storage.interface';
import {
  buildLttbStreamPreview,
  resolveZoneBoundaries,
} from '../metrics/engine';
import { MetricsService } from '../metrics/metrics.service';

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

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
        streamR2Key: activities.streamR2Key,
        createdAt: activities.createdAt,
      })
      .from(activities)
      .where(eq(activities.userId, userId))
      .orderBy(desc(activities.startedAt))
      .limit(limit)
      .offset(offset);

    const activityIds = rows.map((r) => r.id);
    const pbByActivityId = new Map<string, string[]>();
    if (activityIds.length > 0) {
      const pbRows = await db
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
        );

      for (const pb of pbRows) {
        const list = pbByActivityId.get(pb.activityId) ?? [];
        list.push(pb.distanceBucket);
        pbByActivityId.set(pb.activityId, list);
      }
    }

    const items = rows.map((row) => ({
      ...row,
      rtss: row.rtss !== null ? Number(row.rtss) : null,
      hrtss: row.hrtss !== null ? Number(row.hrtss) : null,
      hrDriftPct: row.hrDriftPct !== null ? Number(row.hrDriftPct) : null,
      efficiencyFactor:
        row.efficiencyFactor !== null ? Number(row.efficiencyFactor) : null,
      pbBadges: pbByActivityId.get(row.id) ?? [],
    }));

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

    const [laps, pbRows, gearRows, config, plannedRow] = await Promise.all([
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
    ]);

    const boundaries = resolveZoneBoundaries(config);
    const ngpMps =
      activity.ngpSec && activity.ngpSec > 0 ? 1000 / activity.ngpSec : null;
    const intensityFactor =
      ngpMps !== null && boundaries.thresholdVelocityMps > 0
        ? Math.round((ngpMps / boundaries.thresholdVelocityMps) * 100) / 100
        : null;

    return {
      id: activity.id,
      externalSource: activity.externalSource,
      externalId: activity.externalId,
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
      rtss: activity.rtss !== null ? Number(activity.rtss) : null,
      hrtss: activity.hrtss !== null ? Number(activity.hrtss) : null,
      hrDriftPct:
        activity.hrDriftPct !== null ? Number(activity.hrDriftPct) : null,
      efficiencyFactor:
        activity.efficiencyFactor !== null
          ? Number(activity.efficiencyFactor)
          : null,
      zoneSeconds: activity.zoneSeconds,
      impactAnalysis: activity.impactAnalysis,
      isEstimated: activity.isEstimated,
      matchStatus: activity.matchStatus,
      plannedSession: plannedRow[0] ?? null,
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
    input: { notes?: string | null; gearIds?: string[] },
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

        if (input.notes !== undefined) {
          await tx
            .update(activities)
            .set({ notes: input.notes, updatedAt: new Date() })
            .where(eq(activities.id, activityId));
        } else {
          await tx
            .update(activities)
            .set({ updatedAt: new Date() })
            .where(eq(activities.id, activityId));
        }
      });
    } else if (input.notes !== undefined) {
      await db
        .update(activities)
        .set({ notes: input.notes, updatedAt: new Date() })
        .where(eq(activities.id, activityId));
    }

    return this.getActivityDetail(userId, activityId);
  }
}
