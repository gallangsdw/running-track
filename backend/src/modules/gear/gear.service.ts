import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { and, asc, desc, eq, inArray, sql } from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import { activityGears, gears } from '../../database/schema';
import { SessionType } from '../plan/engine/types';

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type GearSessionTag = 'easy' | 'speed' | 'long';

export function mapSessionTypeToGearTag(
  sessionType: SessionType,
): GearSessionTag | null {
  switch (sessionType) {
    case 'easy':
      return 'easy';
    case 'long':
      return 'long';
    case 'threshold':
    case 'interval':
    case 'race':
      return 'speed';
    case 'rest':
    default:
      return null;
  }
}

@Injectable()
export class GearService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
  ) {}

  private assertUuid(id: string): void {
    if (!UUID_REGEX.test(id)) {
      throw new BadRequestException('Format ID gear tidak valid.');
    }
  }

  async listGears(
    userId: string,
    filters?: { type?: 'shoe' | 'apparel'; includeRetired?: boolean },
  ) {
    const db = this.databaseService.db;
    const conditions = [eq(gears.userId, userId)];

    if (filters?.type) {
      conditions.push(eq(gears.type, filters.type));
    }
    if (filters?.includeRetired === false) {
      conditions.push(eq(gears.isRetired, false));
    }

    const rows = await db
      .select()
      .from(gears)
      .where(and(...conditions))
      .orderBy(desc(gears.isDefault), asc(gears.isRetired), asc(gears.createdAt));

    return {
      items: rows,
    };
  }

  async createGear(
    userId: string,
    input: {
      type: 'shoe' | 'apparel';
      name: string;
      brand?: string | null;
      maxDistanceM?: number | null;
      totalDistanceM?: number;
      sessionTags?: GearSessionTag[];
      isDefault?: boolean;
    },
  ) {
    const db = this.databaseService.db;
    const uniqueTags = Array.from(new Set(input.sessionTags ?? []));

    return db.transaction(async (tx) => {
      if (input.isDefault) {
        await tx
          .update(gears)
          .set({ isDefault: false })
          .where(and(eq(gears.userId, userId), eq(gears.type, input.type)));
      }

      const [created] = await tx
        .insert(gears)
        .values({
          userId,
          type: input.type,
          name: input.name,
          brand: input.brand ?? null,
          maxDistanceM: input.maxDistanceM ?? null,
          totalDistanceM: input.totalDistanceM ?? 0,
          sessionTags: uniqueTags,
          isDefault: Boolean(input.isDefault),
          isRetired: false,
        })
        .returning();

      return created;
    });
  }

  async updateGear(
    userId: string,
    gearId: string,
    input: {
      name?: string;
      brand?: string | null;
      maxDistanceM?: number | null;
      totalDistanceM?: number;
      sessionTags?: GearSessionTag[];
      isDefault?: boolean;
      isRetired?: boolean;
    },
  ) {
    this.assertUuid(gearId);
    const db = this.databaseService.db;

    const [existing] = await db
      .select()
      .from(gears)
      .where(and(eq(gears.id, gearId), eq(gears.userId, userId)))
      .limit(1);

    if (!existing) {
      throw new NotFoundException('Gear tidak ditemukan.');
    }

    return db.transaction(async (tx) => {
      const nextRetired =
        input.isRetired !== undefined ? input.isRetired : existing.isRetired;
      let nextDefault =
        input.isDefault !== undefined ? input.isDefault : existing.isDefault;

      if (nextRetired) {
        nextDefault = false;
      }

      if (nextDefault) {
        await tx
          .update(gears)
          .set({ isDefault: false })
          .where(and(eq(gears.userId, userId), eq(gears.type, existing.type)));
      }

      const [updated] = await tx
        .update(gears)
        .set({
          ...(input.name !== undefined ? { name: input.name } : {}),
          ...(input.brand !== undefined ? { brand: input.brand } : {}),
          ...(input.maxDistanceM !== undefined
            ? { maxDistanceM: input.maxDistanceM }
            : {}),
          ...(input.totalDistanceM !== undefined
            ? { totalDistanceM: input.totalDistanceM }
            : {}),
          ...(input.sessionTags !== undefined
            ? { sessionTags: Array.from(new Set(input.sessionTags)) }
            : {}),
          isDefault: nextDefault,
          isRetired: nextRetired,
        })
        .where(and(eq(gears.id, gearId), eq(gears.userId, userId)))
        .returning();

      return updated;
    });
  }

  async deleteGear(userId: string, gearId: string) {
    this.assertUuid(gearId);
    const db = this.databaseService.db;

    const [deleted] = await db
      .delete(gears)
      .where(and(eq(gears.id, gearId), eq(gears.userId, userId)))
      .returning({ id: gears.id });

    if (!deleted) {
      throw new NotFoundException('Gear tidak ditemukan.');
    }

    return { deleted: true, id: deleted.id };
  }

  /**
   * Menautkan sepatu default aktif ke aktivitas baru hasil ingest
   * dan mengakumulasi odometer totalDistanceM.
   */
  async attachDefaultShoeToActivities(
    userId: string,
    items: Array<{ id: string; distanceM: number }>,
  ): Promise<void> {
    if (items.length === 0) return;

    const db = this.databaseService.db;
    const [defaultShoe] = await db
      .select({ id: gears.id })
      .from(gears)
      .where(
        and(
          eq(gears.userId, userId),
          eq(gears.type, 'shoe'),
          eq(gears.isDefault, true),
          eq(gears.isRetired, false),
        ),
      )
      .limit(1);

    if (!defaultShoe) return;

    const activityIds = items.map((i) => i.id);
    const existingLinks = await db
      .select({
        activityId: activityGears.activityId,
      })
      .from(activityGears)
      .innerJoin(gears, eq(activityGears.gearId, gears.id))
      .where(
        and(
          inArray(activityGears.activityId, activityIds),
          eq(gears.type, 'shoe'),
        ),
      );

    const alreadyHasShoe = new Set(existingLinks.map((l) => l.activityId));
    const toAttach = items.filter((i) => !alreadyHasShoe.has(i.id));
    if (toAttach.length === 0) return;

    const totalAddedDist = toAttach.reduce((s, i) => s + i.distanceM, 0);

    await db.transaction(async (tx) => {
      await tx
        .insert(activityGears)
        .values(
          toAttach.map((item) => ({
            activityId: item.id,
            gearId: defaultShoe.id,
          })),
        )
        .onConflictDoNothing();

      if (totalAddedDist > 0) {
        await tx
          .update(gears)
          .set({
            totalDistanceM: sql`${gears.totalDistanceM} + ${totalAddedDist}`,
          })
          .where(eq(gears.id, defaultShoe.id));
      }
    });
  }

  async getApparelSuggestionsForSessionType(
    userId: string,
    sessionType: SessionType,
  ) {
    const tag = mapSessionTypeToGearTag(sessionType);
    if (!tag) return [];

    const db = this.databaseService.db;
    const rows = await db
      .select({
        id: gears.id,
        name: gears.name,
        brand: gears.brand,
        sessionTags: gears.sessionTags,
      })
      .from(gears)
      .where(
        and(
          eq(gears.userId, userId),
          eq(gears.type, 'apparel'),
          eq(gears.isRetired, false),
        ),
      )
      .orderBy(desc(gears.isDefault), asc(gears.createdAt));

    return rows.filter((r) => r.sessionTags.includes(tag));
  }
}
