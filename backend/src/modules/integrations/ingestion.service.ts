import { randomUUID } from 'node:crypto';
import { Inject, Injectable, Logger, Optional } from '@nestjs/common';
import { and, eq, gte, lte } from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  activityLaps,
  dailyWellness,
  StreamPreviewPayload,
} from '../../database/schema';
import { GearService } from '../gear/gear.service';
import { MetricsService } from '../metrics/metrics.service';
import { buildKmSplitsFromStream } from '../metrics/engine/km-splits';
import {
  buildLttbStreamPreview,
  normalizeStream,
  toColumnarStream,
} from '../metrics/engine/stream-normalizer';
import { PlanService } from '../plan/plan.service';
import { isFuzzyDuplicate, isRunningSport, isStrengthSport } from './ingestion.utils';
import {
  RawActivityPayload,
  RawStreams,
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
    @Inject(MetricsService) private readonly metricsService: MetricsService,
    @Optional() @Inject(PlanService) private readonly planService?: PlanService,
    @Optional() @Inject(GearService) private readonly gearService?: GearService,
  ) {}

  async ingestActivities(
    userId: string,
    payloads: RawActivityPayload[],
  ): Promise<ActivityIngestSummary> {
    const db = this.databaseService.db;
    let inserted = 0;
    let enriched = 0;
    let skippedDuplicates = 0;

    if (payloads.length === 0) {
      return { inserted, enriched, skippedDuplicates };
    }

    const userConfig = await this.metricsService.loadUserMetricsConfig(userId);
    const processedActivityIds: string[] = [];
    const newlyInsertedForGear: Array<{ id: string; distanceM: number }> = [];
    const driftStartKmByActivityId = new Map<string, number | null>();

    for (const payload of payloads) {
      // 1. Exact deduplication: (user_id, external_source, external_id)
      const exactExisting = await db
        .select({
          id: activities.id,
          streamR2Key: activities.streamR2Key,
          streamPreview: activities.streamPreview,
          elapsedSec: activities.elapsedSec,
          movingSec: activities.movingSec,
          distanceM: activities.distanceM,
        })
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
        const existing = exactExisting[0];
        if (
          !this.hasValidGpsInPreview(existing.streamPreview) &&
          this.hasValidGpsInRawStreams(payload.streams)
        ) {
          const normalized = normalizeStream(payload.streams, {
            elapsedSec: existing.elapsedSec,
            movingSec: existing.movingSec,
            distanceM: existing.distanceM,
          });
          const columnarStream = toColumnarStream(normalized);
          const streamPreview = buildLttbStreamPreview(columnarStream, 450);
          const streamKey =
            existing.streamR2Key ?? `streams/${userId}/${existing.id}.json.gz`;

          await this.streamStorage.putStream(streamKey, columnarStream);
          await db
            .update(activities)
            .set({
              streamR2Key: streamKey,
              streamPreview,
              updatedAt: new Date(),
            })
            .where(eq(activities.id, existing.id));

          enriched += 1;
          continue;
        }

        skippedDuplicates += 1;
        continue;
      }

      // 2. Fuzzy deduplication lintas sumber: |Δstarted_at| <= 60s dan |Δdistance| <= 2%
      const windowStart = new Date(payload.startedAt.getTime() - 120_000);
      const windowEnd = new Date(payload.startedAt.getTime() + 120_000);
      const nearby = await db
        .select({
          id: activities.id,
          title: activities.title,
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
          const metrics = await this.metricsService.analyzeAndPrepareActivity(
            userId,
            payload,
            userConfig,
          );
          const streamKey =
            fuzzyMatch.streamR2Key ??
            `streams/${userId}/${fuzzyMatch.id}.json.gz`;

          await this.streamStorage.putStream(streamKey, metrics.columnarStream);
          await db
            .update(activities)
            .set({
              sportType: payload.sportType,
              title: fuzzyMatch.title ?? payload.title ?? null,
              avgPaceSec: metrics.avgPaceSec,
              gapSec: metrics.gapSec,
              ngpSec: metrics.ngpSec,
              avgHr: this.toIntOrNull(fuzzyMatch.avgHr ?? metrics.avgHr),
              maxHr: this.toIntOrNull(metrics.maxHr),
              elevGainM: metrics.elevGainM,
              avgCadence: this.toIntOrNull(metrics.avgCadence),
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
              streamR2Key: streamKey,
              streamPreview: metrics.streamPreview,
              isEstimated:
                fuzzyMatch.avgHr !== null ? false : metrics.isEstimated,
              updatedAt: new Date(),
            })
            .where(eq(activities.id, fuzzyMatch.id));

          if (!isStrengthSport(payload.sportType)) {
            await this.metricsService.upsertDetectedPbs(
              userId,
              fuzzyMatch.id,
              payload.startedAt,
              metrics.detectedPbs,
            );
          }
          processedActivityIds.push(fuzzyMatch.id);
          driftStartKmByActivityId.set(fuzzyMatch.id, metrics.driftStartKm);
          enriched += 1;
        } else {
          skippedDuplicates += 1;
        }
        continue;
      }

      // 3. Insert baru + jalankan Metrics Engine + simpan stream gzip ternormalisasi
      const activityId = randomUUID();
      const metrics = await this.metricsService.analyzeAndPrepareActivity(
        userId,
        payload,
        userConfig,
      );
      const streamKey = `streams/${userId}/${activityId}.json.gz`;

      await this.streamStorage.putStream(streamKey, metrics.columnarStream);

      try {
        await db.transaction(async (tx) => {
          await tx.insert(activities).values({
            id: activityId,
            userId,
            externalSource: payload.source,
            externalId: payload.externalId,
            sportType: payload.sportType,
            title: payload.title ?? null,
            startedAt: payload.startedAt,
            distanceM: metrics.distanceM,
            elapsedSec: Math.max(1, Math.round(metrics.elapsedSec)),
            movingSec: Math.max(1, Math.round(metrics.movingSec)),
            avgPaceSec: metrics.avgPaceSec,
            gapSec: metrics.gapSec,
            ngpSec: metrics.ngpSec,
            avgHr: this.toIntOrNull(metrics.avgHr),
            maxHr: this.toIntOrNull(metrics.maxHr),
            elevGainM: metrics.elevGainM,
            avgCadence: this.toIntOrNull(metrics.avgCadence),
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
            streamR2Key: streamKey,
            streamPreview: metrics.streamPreview,
            isEstimated: metrics.isEstimated,
          });

          const shouldFallbackToKmSplits =
            isRunningSport(payload.sportType) &&
            (payload.laps.length === 0 ||
              (payload.laps.length === 1 && metrics.distanceM > 1200));
          const generatedSplits = shouldFallbackToKmSplits
            ? buildKmSplitsFromStream(metrics.normalized, {
                targetDistanceM: metrics.distanceM,
              })
            : [];
          const lapsToInsert =
            generatedSplits.length > 0 ? generatedSplits : payload.laps;

          if (lapsToInsert.length > 0) {
            await tx.insert(activityLaps).values(
              lapsToInsert.map((lap) => ({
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

        if (!isStrengthSport(payload.sportType)) {
          await this.metricsService.upsertDetectedPbs(
            userId,
            activityId,
            payload.startedAt,
            metrics.detectedPbs,
          );
        }
        processedActivityIds.push(activityId);
        if (isRunningSport(payload.sportType)) {
          newlyInsertedForGear.push({
            id: activityId,
            distanceM: metrics.distanceM,
          });
        }
        driftStartKmByActivityId.set(activityId, metrics.driftStartKm);
        inserted += 1;
      } catch (error) {
        await this.streamStorage.deleteStream(streamKey).catch(() => undefined);
        this.logger.error(
          `Gagal menyimpan aktivitas ${payload.externalId}: ${(error as Error).message}`,
        );
        throw error;
      }
    }

    if (newlyInsertedForGear.length > 0 && this.gearService) {
      await this.gearService.attachDefaultShoeToActivities(
        userId,
        newlyInsertedForGear,
      );
    }

    if (processedActivityIds.length > 0) {
      const matchedAffectedIds = this.planService
        ? await this.planService.autoMatchActivitiesForUser(
            userId,
            processedActivityIds,
          )
        : processedActivityIds;
      const impactRecomputeIds = Array.from(
        new Set([...processedActivityIds, ...matchedAffectedIds]),
      );
      await this.metricsService.recomputeUserDailyWellnessAndImpacts(
        userId,
        impactRecomputeIds,
        driftStartKmByActivityId,
      );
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
          vo2max:
            day.vo2max !== undefined && day.vo2max !== null
              ? String(day.vo2max)
              : null,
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

    await this.metricsService.recomputeUserDailyWellnessAndImpacts(userId, []);

    return upserted;
  }

  private isValidCoordinate(lat: unknown, lng: unknown): boolean {
    return (
      typeof lat === 'number' &&
      typeof lng === 'number' &&
      Number.isFinite(lat) &&
      Number.isFinite(lng) &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180 &&
      !(lat === 0 && lng === 0)
    );
  }

  private hasValidGpsInPreview(
    preview: StreamPreviewPayload | null | undefined,
  ): boolean {
    const lat = preview?.lat;
    const lng = preview?.lng;
    if (!Array.isArray(lat) || !Array.isArray(lng)) {
      return false;
    }
    const len = Math.min(lat.length, lng.length);
    for (let i = 0; i < len; i += 1) {
      if (this.isValidCoordinate(lat[i], lng[i])) {
        return true;
      }
    }
    return false;
  }

  private hasValidGpsInRawStreams(streams: RawStreams | undefined): boolean {
    const latlng = streams?.latlng;
    if (!Array.isArray(latlng)) {
      return false;
    }
    return latlng.some(
      (coord) =>
        Array.isArray(coord) &&
        coord.length >= 2 &&
        this.isValidCoordinate(coord[0], coord[1]),
    );
  }

  private toIntOrNull(value: number | null | undefined): number | null {
    return typeof value === 'number' && Number.isFinite(value)
      ? Math.round(value)
      : null;
  }
}
