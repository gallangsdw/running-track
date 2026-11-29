import { Inject, Injectable } from '@nestjs/common';
import { desc, eq, sql } from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import { activities } from '../../database/schema';

@Injectable()
export class ActivitiesService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
  ) {}

  async listActivities(
    userId: string,
    pagination: { limit: number; offset: number },
  ) {
    const db = this.databaseService.db;
    const limit = Math.min(100, Math.max(1, pagination.limit));
    const offset = Math.max(0, pagination.offset);

    const items = await db
      .select({
        id: activities.id,
        externalSource: activities.externalSource,
        externalId: activities.externalId,
        startedAt: activities.startedAt,
        distanceM: activities.distanceM,
        elapsedSec: activities.elapsedSec,
        movingSec: activities.movingSec,
        avgPaceSec: activities.avgPaceSec,
        avgHr: activities.avgHr,
        maxHr: activities.maxHr,
        elevGainM: activities.elevGainM,
        avgCadence: activities.avgCadence,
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
}
