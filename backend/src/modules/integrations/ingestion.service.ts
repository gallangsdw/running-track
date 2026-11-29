import { randomUUID } from 'node:crypto';
import { Inject, Injectable, Logger } from '@nestjs/common';
import { and, eq, gte, lte } from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  activityLaps,
  dailyWellness,
} from '../../database/schema';
import {
  buildColumnarStream,
  buildStreamPreview,
  isFuzzyDuplicate,
} from './ingestion.utils';
import {
  RawActivityPayload,
  RawWellnessDay,
} from './providers/data-provider.interface';
import {
  STREAM_STORAGE,
  StreamStorage,
} from './storage/stream-storage.interface';

export interface ActivityIngestSummary {
  inserted: number;
  enriched: number;
  skippedDuplicates: number;
}

@Injectable()
export class IngestionService {
  private readonly logger = new Logger(IngestionService.name);

  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(STREAM_STORAGE) private readonly streamStorage: StreamStorage,
  ) {}

  async ingestActivities(
    userId: string,
    payloads: RawActivityPayload[],
  ): Promise<ActivityIngestSummary> {
    const db = this.databaseService.db;
    let inserted = 0;
    let enriched = 0;
    let skippedDuplicates = 0;

    for (const payload of payloads) {
      // 1. Exact deduplication: (user_id, external_source, external_id)
      const exactExisting = await db
        .select({ id: activities.id })
        .from(activities)
        .where(
          and(
            eq(activities.userId, userId),
            eq(activities.externalSource, payload.source),
            eq(activities.externalId, payload.externalId),
          ),
        )
        .limit(1);

      if (exactExisting.length > 0) {
        skippedDuplicates += 1;
        continue;
      }

      // 2. Fuzzy deduplication lintas sumber: |Δstarted_at| <= 60s dan |Δdistance| <= 2%
      const windowStart = new Date(payload.startedAt.getTime() - 120_000);
      const windowEnd = new Date(payload.startedAt.getTime() + 120_000);
      const nearby = await db
        .select({
          id: activities.id,
          startedAt: activities.startedAt,
          distanceM: activities.distanceM,
          avgHr: activities.avgHr,
          streamR2Key: activities.streamR2Key,
        })
        .from(activities)
        .where(
          and(
            eq(activities.userId, userId),
            gte(activities.startedAt, windowStart),
            lte(activities.startedAt, windowEnd),
          ),
        );

      const fuzzyMatch = nearby.find((row) =>
        isFuzzyDuplicate(
          { startedAt: payload.startedAt, distanceM: payload.distanceM },
          { startedAt: row.startedAt, distanceM: row.distanceM },
        ),
      );

      if (fuzzyMatch) {
        const shouldEnrich =
          (fuzzyMatch.avgHr === null && payload.hasHeartRate) ||
          (!fuzzyMatch.streamR2Key && payload.streams.time.length > 0);

        if (shouldEnrich) {
          const columnar = buildColumnarStream(payload.streams);
          const preview = buildStreamPreview(columnar, 450);
          const streamKey =
            fuzzyMatch.streamR2Key ??
            `streams/${userId}/${fuzzyMatch.id}.json.gz`;

          await this.streamStorage.putStream(streamKey, columnar);
          await db
            .update(activities)
            .set({
              avgHr: this.toIntOrNull(fuzzyMatch.avgHr ?? payload.avgHr),
              maxHr: this.toIntOrNull(payload.maxHr),
              streamR2Key: streamKey,
              streamPreview: preview,
              isEstimated: !(fuzzyMatch.avgHr !== null || payload.hasHeartRate),
              updatedAt: new Date(),
            })
            .where(eq(activities.id, fuzzyMatch.id));
          enriched += 1;
        } else {
          skippedDuplicates += 1;
        }
        continue;
      }

      // 3. Insert baru + simpan stream gzip columnar
      const activityId = randomUUID();
      const columnar = buildColumnarStream(payload.streams);
      const preview = buildStreamPreview(columnar, 450);
      const streamKey = `streams/${userId}/${activityId}.json.gz`;
      const avgPaceSec =
        payload.distanceM > 0
          ? Math.round(((payload.movingSec / payload.distanceM) * 1000) * 10) / 10
          : null;

      await this.streamStorage.putStream(streamKey, columnar);

      try {
        await db.transaction(async (tx) => {
          await tx.insert(activities).values({
            id: activityId,
            userId,
            externalSource: payload.source,
            externalId: payload.externalId,
            startedAt: payload.startedAt,
            distanceM: payload.distanceM,
            elapsedSec: Math.max(1, Math.round(payload.elapsedSec)),
            movingSec: Math.max(1, Math.round(payload.movingSec)),
            avgPaceSec,
            avgHr: this.toIntOrNull(payload.avgHr),
            maxHr: this.toIntOrNull(payload.maxHr),
            elevGainM: payload.elevationGainM ?? null,
            avgCadence: this.toIntOrNull(payload.avgCadence),
            streamR2Key: streamKey,
            streamPreview: preview,
            isEstimated: !payload.hasHeartRate,
          });

          if (payload.laps.length > 0) {
            await tx.insert(activityLaps).values(
              payload.laps.map((lap) => ({
                activityId,
                lapIndex: lap.lapIndex,
                distanceM: lap.distanceM,
                durationSec: Math.max(1, Math.round(lap.durationSec)),
                avgPaceSec: lap.avgPaceSec ?? null,
                avgHr: this.toIntOrNull(lap.avgHr),
                elevGainM: lap.elevGainM ?? null,
                avgCadence: this.toIntOrNull(lap.avgCadence),
              })),
            );
          }
        });
        inserted += 1;
      } catch (error) {
        await this.streamStorage.deleteStream(streamKey).catch(() => undefined);
        this.logger.error(
          `Gagal menyimpan aktivitas ${payload.externalId}: ${(error as Error).message}`,
        );
        throw error;
      }
    }

    return { inserted, enriched, skippedDuplicates };
  }

  async ingestWellness(userId: string, days: RawWellnessDay[]): Promise<number> {
    if (days.length === 0) {
      return 0;
    }

    const db = this.databaseService.db;
    let upserted = 0;

    for (const day of days) {
      await db
        .insert(dailyWellness)
        .values({
          userId,
          date: day.date,
          sleepScore: this.toIntOrNull(day.sleepScore),
          sleepSec: this.toIntOrNull(day.sleepSec),
          rhr: this.toIntOrNull(day.rhr),
          vo2max: day.vo2max !== undefined && day.vo2max !== null ? String(day.vo2max) : null,
          hrvRmssd:
            day.hrvRmssd !== undefined && day.hrvRmssd !== null
              ? String(day.hrvRmssd)
              : null,
        })
        .onConflictDoUpdate({
          target: [dailyWellness.userId, dailyWellness.date],
          set: {
            sleepScore: this.toIntOrNull(day.sleepScore),
            sleepSec: this.toIntOrNull(day.sleepSec),
            rhr: this.toIntOrNull(day.rhr),
            vo2max:
              day.vo2max !== undefined && day.vo2max !== null
                ? String(day.vo2max)
                : null,
            hrvRmssd:
              day.hrvRmssd !== undefined && day.hrvRmssd !== null
                ? String(day.hrvRmssd)
                : null,
          },
        });
      upserted += 1;
    }

    return upserted;
  }

  private toIntOrNull(value: number | null | undefined): number | null {
    return typeof value === 'number' && Number.isFinite(value)
      ? Math.round(value)
      : null;
  }
}
