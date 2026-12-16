import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import {
  and,
  asc,
  desc,
  eq,
  gte,
  inArray,
  isNull,
  lt,
  lte,
  ne,
  notInArray,
} from 'drizzle-orm';
import { DatabaseService } from '../../database/database.service';
import {
  activities,
  dailyWellness,
  pausePeriods,
  planRevisions,
  plannedSessions,
  trainingBlocks,
  userTrainingSettings,
} from '../../database/schema';
import { GearService } from '../gear/gear.service';
import { MetricsService } from '../metrics/metrics.service';
import {
  BlockPhase,
  PlanSessionSegment,
  SessionStatus,
  SessionType,
  ShiftableSession,
  TrainingMethodology,
  addDaysUtc,
  computeAutoShift,
  generateTrainingBlock,
  resolveDayActivityMatches,
} from './engine';

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const WIB_OFFSET_MS = 7 * 3_600_000;

export function toWibDateString(date: Date): string {
  return new Date(date.getTime() + WIB_OFFSET_MS).toISOString().slice(0, 10);
}

function getTodayWibDate(): string {
  return toWibDateString(new Date());
}

@Injectable()
export class PlanService {
  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(MetricsService) private readonly metricsService: MetricsService,
    @Optional() @Inject(GearService) private readonly gearService?: GearService,
  ) {}

  private assertUuid(id: string, label = 'ID'): void {
    if (!UUID_REGEX.test(id)) {
      throw new BadRequestException(`Format ${label} tidak valid.`);
    }
  }

  private async estimateInitialWeeklyVolumeKm(
    userId: string,
    eventDistanceM?: number,
  ): Promise<number> {
    const db = this.databaseService.db;
    const since = new Date(Date.now() - 28 * 86_400_000);
    const recent = await db
      .select({ distanceM: activities.distanceM })
      .from(activities)
      .where(
        and(
          eq(activities.userId, userId),
          gte(activities.startedAt, since),
          ne(activities.sportType, 'Strength'),
        ),
      );

    const minByEventKm =
      eventDistanceM && eventDistanceM >= 21_000
        ? 25
        : eventDistanceM && eventDistanceM >= 10_000
          ? 18
          : 12;

    if (recent.length === 0) return Math.max(20, minByEventKm);
    const totalKm = recent.reduce((s, a) => s + a.distanceM, 0) / 1000;
    return Math.max(minByEventKm, Math.round((totalKm / 4) * 10) / 10);
  }

  private async buildBlockGenerationInput(
    userId: string,
    dto: {
      eventName: string;
      eventDistanceM: number;
      eventDate: string;
      startDate?: string;
      targetTimeSec?: number | null;
      methodology?: TrainingMethodology;
      trainingDaysPerWeek?: number;
      longRunDayOfWeek?: number;
      initialWeeklyVolumeKm?: number;
      includeStrength?: boolean;
    },
  ) {
    const db = this.databaseService.db;
    const startDate = dto.startDate ?? getTodayWibDate();
    if (dto.eventDate <= startDate) {
      throw new BadRequestException(
        'Tanggal event harus lebih besar dari tanggal mulai.',
      );
    }

    const [settingsRows, wellnessRows, fallbackWeeklyKm] = await Promise.all([
      db
        .select()
        .from(userTrainingSettings)
        .where(eq(userTrainingSettings.userId, userId))
        .limit(1),
      db
        .select({ ctl: dailyWellness.ctl })
        .from(dailyWellness)
        .where(eq(dailyWellness.userId, userId))
        .orderBy(desc(dailyWellness.date))
        .limit(1),
      dto.initialWeeklyVolumeKm !== undefined
        ? Promise.resolve(dto.initialWeeklyVolumeKm)
        : this.estimateInitialWeeklyVolumeKm(userId, dto.eventDistanceM),
    ]);

    const settings = settingsRows[0];
    const currentCtl = wellnessRows[0]?.ctl ? Number(wellnessRows[0].ctl) : 0;

    return {
      eventName: dto.eventName,
      eventDistanceM: dto.eventDistanceM,
      eventDate: dto.eventDate,
      startDate,
      targetTimeSec: dto.targetTimeSec ?? null,
      methodology: dto.methodology ?? 'threshold',
      trainingDaysPerWeek: dto.trainingDaysPerWeek ?? 4,
      longRunDayOfWeek: dto.longRunDayOfWeek ?? 0,
      initialWeeklyVolumeKm: fallbackWeeklyKm,
      currentCtl,
      thresholdPaceSec: settings?.thresholdPaceSec ?? null,
      lthr: settings?.lthr ?? null,
      hrMax: settings?.hrMax ?? null,
      vdot: settings?.vdot ? Number(settings.vdot) : null,
      includeStrength: dto.includeStrength ?? true,
    };
  }

  async previewBlock(
    userId: string,
    dto: {
      eventName: string;
      eventDistanceM: number;
      eventDate: string;
      startDate?: string;
      targetTimeSec?: number | null;
      methodology?: TrainingMethodology;
      trainingDaysPerWeek?: number;
      longRunDayOfWeek?: number;
      initialWeeklyVolumeKm?: number;
      includeStrength?: boolean;
    },
  ) {
    const input = await this.buildBlockGenerationInput(userId, dto);
    const generated = generateTrainingBlock(input);

    return {
      ...generated,
      firstWeekPreview: generated.sessions.slice(0, 7),
    };
  }

  async createBlock(
    userId: string,
    dto: {
      eventName: string;
      eventDistanceM: number;
      eventDate: string;
      startDate?: string;
      targetTimeSec?: number | null;
      methodology?: TrainingMethodology;
      trainingDaysPerWeek?: number;
      longRunDayOfWeek?: number;
      initialWeeklyVolumeKm?: number;
      confirmRisk?: boolean;
    },
  ) {
    const input = await this.buildBlockGenerationInput(userId, dto);
    const generated = generateTrainingBlock(input);

    if (generated.requiresRiskConfirmation && !dto.confirmRisk) {
      throw new BadRequestException({
        message:
          'Metodologi Norwegian memerlukan konfirmasi risiko karena volume/CTL berada di bawah ambang aman.',
        requiresRiskConfirmation: true,
        riskWarnings: generated.riskWarnings,
      });
    }

    const db = this.databaseService.db;

    const createdBlock = await db.transaction(async (tx) => {
      await tx
        .update(trainingBlocks)
        .set({ status: 'cancelled' })
        .where(
          and(
            eq(trainingBlocks.userId, userId),
            inArray(trainingBlocks.status, ['active', 'recovery']),
          ),
        );

      const [block] = await tx
        .insert(trainingBlocks)
        .values({
          userId,
          eventName: dto.eventName,
          eventDistanceM: Math.round(dto.eventDistanceM),
          eventDate: dto.eventDate,
          targetTimeSec: dto.targetTimeSec
            ? Math.round(dto.targetTimeSec)
            : null,
          methodology: input.methodology,
          status: 'active',
          recoveryEndDate: generated.recoveryEndDate,
        })
        .returning();

      if (generated.sessions.length > 0) {
        await tx.insert(plannedSessions).values(
          generated.sessions.map((s) => ({
            blockId: block.id,
            userId,
            scheduledDate: s.scheduledDate,
            phase: s.phase,
            sessionType: s.sessionType,
            title: s.title,
            targetDistanceM:
              s.targetDistanceM !== null ? Math.round(s.targetDistanceM) : null,
            targetDurationSec:
              s.targetDurationSec !== null
                ? Math.round(s.targetDurationSec)
                : null,
            targetPaceMinSec:
              s.targetPaceMinSec !== null
                ? Math.round(s.targetPaceMinSec)
                : null,
            targetPaceMaxSec:
              s.targetPaceMaxSec !== null
                ? Math.round(s.targetPaceMaxSec)
                : null,
            targetHrMin:
              s.targetHrMin !== null ? Math.round(s.targetHrMin) : null,
            targetHrMax:
              s.targetHrMax !== null ? Math.round(s.targetHrMax) : null,
            targetLoad: s.targetLoad !== null ? s.targetLoad.toFixed(2) : null,
            segments: s.segments as unknown as Array<Record<string, unknown>>,
            notes: s.notes,
            status: 'scheduled',
          })),
        );
      }

      return block;
    });

    return {
      block: createdBlock,
      sessionsCount: generated.sessions.length,
      phases: generated.phases,
      weeklySummary: generated.weeklySummary,
    };
  }

  async getCurrentPlan(
    userId: string,
    range?: { from?: string; to?: string },
  ) {
    const db = this.databaseService.db;
    const [appMode, activeBlockRows, activePauseRows] = await Promise.all([
      this.metricsService.resolveAppMode(userId),
      db
        .select()
        .from(trainingBlocks)
        .where(
          and(
            eq(trainingBlocks.userId, userId),
            inArray(trainingBlocks.status, ['active', 'recovery']),
          ),
        )
        .limit(1),
      db
        .select()
        .from(pausePeriods)
        .where(and(eq(pausePeriods.userId, userId), isNull(pausePeriods.endedAt)))
        .orderBy(desc(pausePeriods.startedAt))
        .limit(1),
    ]);

    const activeBlock = activeBlockRows[0] ?? null;
    const activePause = activePauseRows[0] ?? null;

    if (!activeBlock) {
      return {
        appMode,
        activeBlock: null,
        activePause,
        sessions: [],
        needsConfirmationSessions: [],
        latestUndoableRevisionId: null,
      };
    }

    const conditions = [eq(plannedSessions.blockId, activeBlock.id)];
    if (range?.from) {
      conditions.push(gte(plannedSessions.scheduledDate, range.from));
    }
    if (range?.to) {
      conditions.push(lte(plannedSessions.scheduledDate, range.to));
    }

    const [sessions, needsConfirmation, latestRevisions] = await Promise.all([
      db
        .select()
        .from(plannedSessions)
        .where(and(...conditions))
        .orderBy(asc(plannedSessions.scheduledDate)),
      db
        .select()
        .from(plannedSessions)
        .where(
          and(
            eq(plannedSessions.blockId, activeBlock.id),
            eq(plannedSessions.status, 'needs_confirmation'),
          ),
        )
        .orderBy(asc(plannedSessions.scheduledDate)),
      db
        .select({ id: planRevisions.id })
        .from(planRevisions)
        .where(
          and(
            eq(planRevisions.blockId, activeBlock.id),
            eq(planRevisions.isUndone, false),
          ),
        )
        .orderBy(desc(planRevisions.createdAt))
        .limit(1),
    ]);

    return {
      appMode,
      activeBlock,
      activePause,
      sessions,
      needsConfirmationSessions: needsConfirmation,
      latestUndoableRevisionId: latestRevisions[0]?.id ?? null,
    };
  }

  async cancelCurrentPlan(userId: string) {
    const db = this.databaseService.db;

    return db.transaction(async (tx) => {
      const [activeBlock] = await tx
        .select({ id: trainingBlocks.id, status: trainingBlocks.status })
        .from(trainingBlocks)
        .where(
          and(
            eq(trainingBlocks.userId, userId),
            inArray(trainingBlocks.status, ['active', 'recovery']),
          ),
        )
        .limit(1);

      if (!activeBlock) {
        throw new NotFoundException(
          'Tidak ada training block aktif untuk dibatalkan.',
        );
      }

      // Soft-cancel block without touching planned_sessions, plan_revisions, or linked activities.
      await tx
        .update(trainingBlocks)
        .set({ status: 'cancelled' })
        .where(eq(trainingBlocks.id, activeBlock.id));

      // Close any open pause periods so resolveAppMode(userId) returns 'free'.
      const closedPauses = await tx
        .update(pausePeriods)
        .set({ endedAt: new Date() })
        .where(
          and(
            eq(pausePeriods.userId, userId),
            isNull(pausePeriods.endedAt),
          ),
        )
        .returning({ id: pausePeriods.id });

      return {
        mode: 'free' as const,
        cancelledBlockId: activeBlock.id,
        closedPauseCount: closedPauses.length,
      };
    });
  }

  async getSessionDetail(userId: string, sessionId: string) {
    this.assertUuid(sessionId, 'ID sesi');
    const db = this.databaseService.db;

    const [session] = await db
      .select()
      .from(plannedSessions)
      .where(
        and(
          eq(plannedSessions.id, sessionId),
          eq(plannedSessions.userId, userId),
        ),
      )
      .limit(1);

    if (!session) {
      throw new NotFoundException('Sesi latihan tidak ditemukan.');
    }

    const [linkedActivity, apparelSuggestions] = await Promise.all([
      session.linkedActivityId
        ? db
            .select({
              id: activities.id,
              startedAt: activities.startedAt,
              distanceM: activities.distanceM,
              movingSec: activities.movingSec,
              avgPaceSec: activities.avgPaceSec,
              avgHr: activities.avgHr,
              impactAnalysis: activities.impactAnalysis,
            })
            .from(activities)
            .where(eq(activities.id, session.linkedActivityId))
            .limit(1)
            .then((rows) => rows[0] ?? null)
        : Promise.resolve(null),
      this.gearService
        ? this.gearService.getApparelSuggestionsForSessionType(
            userId,
            session.sessionType as SessionType,
          )
        : Promise.resolve([]),
    ]);

    return {
      session,
      linkedActivity,
      apparelSuggestions,
    };
  }

  async updateSession(
    userId: string,
    sessionId: string,
    input: { notes?: string | null; status?: 'scheduled' | 'skipped' | 'completed' },
  ) {
    this.assertUuid(sessionId, 'ID sesi');
    const db = this.databaseService.db;

    const [updated] = await db
      .update(plannedSessions)
      .set({
        ...(input.notes !== undefined ? { notes: input.notes } : {}),
        ...(input.status !== undefined ? { status: input.status } : {}),
      })
      .where(
        and(
          eq(plannedSessions.id, sessionId),
          eq(plannedSessions.userId, userId),
        ),
      )
      .returning();

    if (!updated) {
      throw new NotFoundException('Sesi latihan tidak ditemukan.');
    }

    return updated;
  }

  async resolveMissedSession(
    userId: string,
    sessionId: string,
    action: 'skip' | 'shift' | 'ignore',
  ) {
    this.assertUuid(sessionId, 'ID sesi');
    const db = this.databaseService.db;

    const [session] = await db
      .select()
      .from(plannedSessions)
      .where(
        and(
          eq(plannedSessions.id, sessionId),
          eq(plannedSessions.userId, userId),
        ),
      )
      .limit(1);

    if (!session) {
      throw new NotFoundException('Sesi latihan tidak ditemukan.');
    }

    if (session.sessionType === 'rest') {
      throw new BadRequestException(
        'Sesi istirahat (rest) tidak memerlukan resolusi missed session.',
      );
    }

    if (session.status === 'completed' || session.linkedActivityId !== null) {
      throw new BadRequestException(
        'Sesi yang sudah selesai atau tertaut aktivitas tidak dapat diubah via resolve-missed.',
      );
    }

    if (action === 'skip') {
      const [updated] = await db
        .update(plannedSessions)
        .set({ status: 'skipped' })
        .where(eq(plannedSessions.id, sessionId))
        .returning();
      return { action, session: updated };
    }

    if (action === 'ignore') {
      const [updated] = await db
        .update(plannedSessions)
        .set({ status: 'scheduled' })
        .where(eq(plannedSessions.id, sessionId))
        .returning();
      return { action, session: updated };
    }

    // action === 'shift' -> Auto-Shift + snapshot ke plan_revisions
    const allBlockSessions = await db
      .select()
      .from(plannedSessions)
      .where(eq(plannedSessions.blockId, session.blockId))
      .orderBy(asc(plannedSessions.scheduledDate));

    const shiftables: ShiftableSession[] = allBlockSessions.map((s) => ({
      id: s.id,
      scheduledDate: s.scheduledDate,
      phase: s.phase as BlockPhase,
      sessionType: s.sessionType as SessionType,
      title: s.title,
      targetDistanceM: s.targetDistanceM,
      targetDurationSec: s.targetDurationSec,
      targetPaceMinSec: s.targetPaceMinSec,
      targetPaceMaxSec: s.targetPaceMaxSec,
      targetHrMin: s.targetHrMin,
      targetHrMax: s.targetHrMax,
      targetLoad: s.targetLoad !== null ? Number(s.targetLoad) : null,
      segments: (s.segments as PlanSessionSegment[] | null) ?? null,
      notes: s.notes,
      status: s.status as SessionStatus,
      linkedActivityId: s.linkedActivityId,
    }));

    const shiftResult = computeAutoShift(
      shiftables,
      sessionId,
      getTodayWibDate(),
    );

    if (!shiftResult.shifted) {
      throw new BadRequestException(shiftResult.reason);
    }

    const beforeMap = new Map(allBlockSessions.map((s) => [s.id, s]));

    const revision = await db.transaction(async (tx) => {
      const [rev] = await tx
        .insert(planRevisions)
        .values({
          blockId: session.blockId,
          reason: `auto_shift:${sessionId}`,
          snapshotSessions: allBlockSessions as unknown as Array<
            Record<string, unknown>
          >,
          isUndone: false,
        })
        .returning();

      for (const updated of shiftResult.updatedSessions) {
        const prev = beforeMap.get(updated.id);
        if (!prev) continue;
        const changed =
          prev.status !== updated.status ||
          prev.sessionType !== updated.sessionType ||
          prev.title !== updated.title ||
          prev.targetDistanceM !== updated.targetDistanceM ||
          prev.targetDurationSec !== updated.targetDurationSec ||
          prev.notes !== updated.notes;

        if (changed) {
          await tx
            .update(plannedSessions)
            .set({
              sessionType: updated.sessionType,
              title: updated.title,
              targetDistanceM: updated.targetDistanceM,
              targetDurationSec: updated.targetDurationSec,
              targetPaceMinSec: updated.targetPaceMinSec,
              targetPaceMaxSec: updated.targetPaceMaxSec,
              targetHrMin: updated.targetHrMin,
              targetHrMax: updated.targetHrMax,
              targetLoad:
                updated.targetLoad !== null
                  ? updated.targetLoad.toFixed(2)
                  : null,
              segments: updated.segments as unknown as Array<
                Record<string, unknown>
              >,
              notes: updated.notes,
              status: updated.status,
            })
            .where(eq(plannedSessions.id, updated.id));
        }
      }

      return rev;
    });

    return {
      action: 'shift',
      shifted: true,
      revisionId: revision.id,
      shiftedToDate: shiftResult.shiftedToDate,
      targetSessionId: shiftResult.targetSessionId,
      banner: 'Rencana digeser · Batalkan',
    };
  }

  async undoRevision(userId: string, revisionId: string) {
    this.assertUuid(revisionId, 'ID revisi');
    const db = this.databaseService.db;

    const [row] = await db
      .select({
        revision: planRevisions,
        blockUserId: trainingBlocks.userId,
      })
      .from(planRevisions)
      .innerJoin(trainingBlocks, eq(planRevisions.blockId, trainingBlocks.id))
      .where(
        and(
          eq(planRevisions.id, revisionId),
          eq(trainingBlocks.userId, userId),
        ),
      )
      .limit(1);

    if (!row) {
      throw new NotFoundException('Revisi rencana tidak ditemukan.');
    }

    if (row.revision.isUndone) {
      throw new BadRequestException('Revisi ini sudah dibatalkan sebelumnya.');
    }

    const snapshot = row.revision.snapshotSessions as Array<{
      id: string;
      sessionType: string;
      title: string;
      targetDistanceM: number | null;
      targetDurationSec: number | null;
      targetPaceMinSec: number | null;
      targetPaceMaxSec: number | null;
      targetHrMin: number | null;
      targetHrMax: number | null;
      targetLoad: string | null;
      segments: Array<Record<string, unknown>> | null;
      notes: string | null;
      status: string;
    }>;

    const currentSessions = await db
      .select()
      .from(plannedSessions)
      .where(eq(plannedSessions.blockId, row.revision.blockId));
    const currentById = new Map(currentSessions.map((s) => [s.id, s]));

    const toRestore = snapshot.filter((snap) => {
      const curr = currentById.get(snap.id);
      if (!curr) return false;
      const differs =
        curr.sessionType !== snap.sessionType ||
        curr.title !== snap.title ||
        curr.targetDistanceM !== snap.targetDistanceM ||
        curr.targetDurationSec !== snap.targetDurationSec ||
        curr.targetPaceMinSec !== snap.targetPaceMinSec ||
        curr.targetPaceMaxSec !== snap.targetPaceMaxSec ||
        curr.targetHrMin !== snap.targetHrMin ||
        curr.targetHrMax !== snap.targetHrMax ||
        curr.targetLoad !== snap.targetLoad ||
        curr.notes !== snap.notes ||
        curr.status !== snap.status ||
        JSON.stringify(curr.segments) !== JSON.stringify(snap.segments);

      if (differs && (curr.status === 'completed' || curr.linkedActivityId !== null)) {
        throw new BadRequestException(
          'Tidak dapat membatalkan revisi karena sesi hasil pergeseran sudah selesai/tertaut aktivitas.',
        );
      }
      return differs;
    });

    await db.transaction(async (tx) => {
      for (const snap of toRestore) {
        await tx
          .update(plannedSessions)
          .set({
            sessionType: snap.sessionType,
            title: snap.title,
            targetDistanceM: snap.targetDistanceM,
            targetDurationSec: snap.targetDurationSec,
            targetPaceMinSec: snap.targetPaceMinSec,
            targetPaceMaxSec: snap.targetPaceMaxSec,
            targetHrMin: snap.targetHrMin,
            targetHrMax: snap.targetHrMax,
            targetLoad: snap.targetLoad,
            segments: snap.segments,
            notes: snap.notes,
            status: snap.status,
          })
          .where(
            and(
              eq(plannedSessions.id, snap.id),
              eq(plannedSessions.blockId, row.revision.blockId),
            ),
          );
      }

      await tx
        .update(planRevisions)
        .set({ isUndone: true })
        .where(eq(planRevisions.id, revisionId));
    });

    return {
      undone: true,
      revisionId,
      restoredCount: toRestore.length,
    };
  }

  async startPause(
    userId: string,
    input: { reason: 'injury' | 'sick' | 'busy'; plannedEndDate?: string | null },
  ) {
    const db = this.databaseService.db;

    const [existingOpen] = await db
      .select({ id: pausePeriods.id })
      .from(pausePeriods)
      .where(and(eq(pausePeriods.userId, userId), isNull(pausePeriods.endedAt)))
      .limit(1);

    if (existingOpen) {
      throw new BadRequestException('Mode Jeda sudah aktif saat ini.');
    }

    const [activeBlock] = await db
      .select({ id: trainingBlocks.id })
      .from(trainingBlocks)
      .where(
        and(
          eq(trainingBlocks.userId, userId),
          inArray(trainingBlocks.status, ['active', 'recovery']),
        ),
      )
      .limit(1);

    const [created] = await db
      .insert(pausePeriods)
      .values({
        userId,
        blockId: activeBlock?.id ?? null,
        reason: input.reason,
        plannedEndDate: input.plannedEndDate ?? null,
      })
      .returning();

    return {
      appMode: 'jeda',
      pause: created,
    };
  }

  async endPause(userId: string) {
    const db = this.databaseService.db;

    const [existingOpen] = await db
      .select({ id: pausePeriods.id })
      .from(pausePeriods)
      .where(and(eq(pausePeriods.userId, userId), isNull(pausePeriods.endedAt)))
      .orderBy(desc(pausePeriods.startedAt))
      .limit(1);

    if (!existingOpen) {
      throw new BadRequestException('Tidak ada Mode Jeda yang sedang aktif.');
    }

    const [ended] = await db
      .update(pausePeriods)
      .set({ endedAt: new Date() })
      .where(eq(pausePeriods.id, existingOpen.id))
      .returning();

    const appMode = await this.metricsService.resolveAppMode(userId);
    return {
      ended: true,
      pause: ended,
      appMode,
    };
  }

  async listRaces(userId: string) {
    const db = this.databaseService.db;
    const blocks = await db
      .select()
      .from(trainingBlocks)
      .where(
        and(
          eq(trainingBlocks.userId, userId),
          ne(trainingBlocks.status, 'cancelled'),
        ),
      )
      .orderBy(desc(trainingBlocks.eventDate));

    if (blocks.length === 0) {
      return { items: [] };
    }

    const blockIds = blocks.map((b) => b.id);
    const raceSessions = await db
      .select()
      .from(plannedSessions)
      .where(
        and(
          inArray(plannedSessions.blockId, blockIds),
          eq(plannedSessions.sessionType, 'race'),
        ),
      );

    const activityIds = raceSessions
      .map((s) => s.linkedActivityId)
      .filter((id): id is string => id !== null);

    const linkedActs =
      activityIds.length > 0
        ? await db
            .select({
              id: activities.id,
              startedAt: activities.startedAt,
              distanceM: activities.distanceM,
              elapsedSec: activities.elapsedSec,
              movingSec: activities.movingSec,
              avgPaceSec: activities.avgPaceSec,
            })
            .from(activities)
            .where(inArray(activities.id, activityIds))
        : [];

    const actById = new Map(linkedActs.map((a) => [a.id, a]));
    const raceByBlockId = new Map(raceSessions.map((r) => [r.blockId, r]));

    return {
      items: blocks.map((block) => {
        const raceSession = raceByBlockId.get(block.id) ?? null;
        const resultActivity = raceSession?.linkedActivityId
          ? actById.get(raceSession.linkedActivityId) ?? null
          : null;
        return {
          ...block,
          raceSessionId: raceSession?.id ?? null,
          resultActivity,
        };
      }),
    };
  }

  /**
   * Hook Auto-Match saat aktivitas baru masuk dari IngestionService (TRD §5.2).
   * Mengembalikan seluruh ID aktivitas yang terdampak (termasuk aktivitas lama di hari sama
   * yang berubah statusnya) agar Impact Engine menghitung ulang seluruhnya.
   */
  async autoMatchActivitiesForUser(
    userId: string,
    activityIds: string[],
  ): Promise<string[]> {
    if (activityIds.length === 0) return [];
    const db = this.databaseService.db;

    const appMode = await this.metricsService.resolveAppMode(userId);
    if (appMode !== 'training') {
      await db
        .update(activities)
        .set({ matchStatus: 'extra', plannedSessionId: null })
        .where(
          and(
            eq(activities.userId, userId),
            inArray(activities.id, activityIds),
          ),
        );
      return activityIds;
    }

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

    if (!activeBlock) return activityIds;

    const targetActs = await db
      .select({
        id: activities.id,
        startedAt: activities.startedAt,
      })
      .from(activities)
      .where(
        and(eq(activities.userId, userId), inArray(activities.id, activityIds)),
      );

    const uniqueDates = Array.from(
      new Set(targetActs.map((a) => toWibDateString(a.startedAt))),
    );
    const affectedIds = new Set<string>(activityIds);

    for (const dateStr of uniqueDates) {
      const dayStart = new Date(`${dateStr}T00:00:00.000+07:00`);
      const dayEnd = new Date(`${dateStr}T23:59:59.999+07:00`);

      const [daySessions, dayActivities] = await Promise.all([
        db
          .select()
          .from(plannedSessions)
          .where(
            and(
              eq(plannedSessions.blockId, activeBlock.id),
              eq(plannedSessions.scheduledDate, dateStr),
              inArray(plannedSessions.status, [
                'scheduled',
                'needs_confirmation',
                'completed',
              ]),
            ),
          )
          .limit(1),
        db
          .select({
            id: activities.id,
            sportType: activities.sportType,
            distanceM: activities.distanceM,
            movingSec: activities.movingSec,
            zoneSeconds: activities.zoneSeconds,
          })
          .from(activities)
          .where(
            and(
              eq(activities.userId, userId),
              gte(activities.startedAt, dayStart),
              lte(activities.startedAt, dayEnd),
            ),
          ),
      ]);

      for (const act of dayActivities) {
        affectedIds.add(act.id);
      }

      const daySession = daySessions[0] ?? null;
      const resolution = resolveDayActivityMatches(
        daySession
          ? {
              id: daySession.id,
              sessionType: daySession.sessionType as SessionType,
              targetDistanceM: daySession.targetDistanceM,
              targetDurationSec: daySession.targetDurationSec,
            }
          : null,
        dayActivities,
      );

      await db.transaction(async (tx) => {
        if (daySession && resolution.linkedActivityId) {
          await tx
            .update(plannedSessions)
            .set({
              linkedActivityId: resolution.linkedActivityId,
              status: 'completed',
            })
            .where(eq(plannedSessions.id, daySession.id));

          await tx
            .update(activities)
            .set({
              matchStatus: 'linked',
              plannedSessionId: daySession.id,
            })
            .where(eq(activities.id, resolution.linkedActivityId));
        }

        if (resolution.extraActivityIds.length > 0) {
          await tx
            .update(activities)
            .set({
              matchStatus: 'extra',
              plannedSessionId: null,
            })
            .where(inArray(activities.id, resolution.extraActivityIds));
        }
      });
    }

    return Array.from(affectedIds);
  }

  /**
   * Cron harian Tier-1 (TRD §10.1 & §5.3):
   * 1. Transisi block active -> recovery setelah event_date
   * 2. Transisi block recovery -> completed setelah recovery_end_date
   * 3. Tandai sesi scheduled terlewat menjadi needs_confirmation (kecuali user sedang Jeda)
   */
  async runDailyCron(targetDate?: string) {
    const todayDate = targetDate ?? getTodayWibDate();
    const db = this.databaseService.db;

    const activePastEvent = await db
      .select()
      .from(trainingBlocks)
      .where(
        and(
          eq(trainingBlocks.status, 'active'),
          lt(trainingBlocks.eventDate, todayDate),
        ),
      );

    let blocksToRecovery = 0;
    for (const block of activePastEvent) {
      const recoveryEnd =
        block.recoveryEndDate ?? addDaysUtc(block.eventDate, 7);
      await db
        .update(trainingBlocks)
        .set({
          status: 'recovery',
          recoveryEndDate: recoveryEnd,
        })
        .where(eq(trainingBlocks.id, block.id));
      blocksToRecovery += 1;
    }

    const recoveryExpired = await db
      .update(trainingBlocks)
      .set({ status: 'completed' })
      .where(
        and(
          eq(trainingBlocks.status, 'recovery'),
          lt(trainingBlocks.recoveryEndDate, todayDate),
        ),
      )
      .returning({ id: trainingBlocks.id });

    // Ambil user yang sedang Mode Jeda aktif agar sesi tidak ditandai missed
    const pausedUsers = await db
      .select({ userId: pausePeriods.userId })
      .from(pausePeriods)
      .where(isNull(pausePeriods.endedAt));
    const pausedUserIds = Array.from(
      new Set(pausedUsers.map((p) => p.userId)),
    );

    const activeBlocks = await db
      .select({ id: trainingBlocks.id })
      .from(trainingBlocks)
      .where(eq(trainingBlocks.status, 'active'));
    const activeBlockIds = activeBlocks.map((b) => b.id);

    let sessionsMarkedNeedsConfirmation = 0;
    if (activeBlockIds.length > 0) {
      const conditions = [
        inArray(plannedSessions.blockId, activeBlockIds),
        eq(plannedSessions.status, 'scheduled'),
        lt(plannedSessions.scheduledDate, todayDate),
        isNull(plannedSessions.linkedActivityId),
        ne(plannedSessions.sessionType, 'rest'),
      ];

      if (pausedUserIds.length > 0) {
        conditions.push(notInArray(plannedSessions.userId, pausedUserIds));
      }

      const marked = await db
        .update(plannedSessions)
        .set({ status: 'needs_confirmation' })
        .where(and(...conditions))
        .returning({ id: plannedSessions.id });

      sessionsMarkedNeedsConfirmation = marked.length;
    }

    return {
      date: todayDate,
      blocksToRecovery,
      blocksToCompleted: recoveryExpired.length,
      sessionsMarkedNeedsConfirmation,
    };
  }
}
