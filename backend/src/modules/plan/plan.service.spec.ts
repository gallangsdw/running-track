import { BadRequestException, NotFoundException } from '@nestjs/common';
import { PgDialect } from 'drizzle-orm/pg-core';
import { describe, expect, it, vi } from 'vitest';
import { pausePeriods, trainingBlocks } from '../../database/schema';
import { PlanService, toWibDateString } from './plan.service';

describe('PlanService', () => {
  it('enforces Norwegian safety guard unless confirmRisk is true', async () => {
    const settingsLimit = vi.fn().mockResolvedValue([]);
    const settingsWhere = vi.fn().mockReturnValue({ limit: settingsLimit });
    const wellnessLimit = vi.fn().mockResolvedValue([{ ctl: '25.00' }]);
    const wellnessOrderBy = vi.fn().mockReturnValue({ limit: wellnessLimit });
    const wellnessWhere = vi.fn().mockReturnValue({ orderBy: wellnessOrderBy });

    let callIdx = 0;
    const select = vi.fn().mockImplementation(() => {
      callIdx += 1;
      if (callIdx === 1) {
        return { from: () => ({ where: settingsWhere }) };
      }
      return { from: () => ({ where: wellnessWhere }) };
    });

    const service = new PlanService(
      { db: { select } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    await expect(
      service.createBlock('u1', {
        eventName: '10K Race',
        eventDistanceM: 10_000,
        startDate: '2026-03-01',
        eventDate: '2026-05-10',
        methodology: 'norwegian',
        trainingDaysPerWeek: 5,
        longRunDayOfWeek: 0,
        initialWeeklyVolumeKm: 30,
        confirmRisk: false,
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('activates and ends Mode Jeda', async () => {
    const limitOpen = vi.fn().mockResolvedValue([]);
    const whereOpen = vi.fn().mockReturnValue({ limit: limitOpen });
    const limitBlock = vi.fn().mockResolvedValue([{ id: 'block-1' }]);
    const whereBlock = vi.fn().mockReturnValue({ limit: limitBlock });

    let selectCount = 0;
    const select = vi.fn().mockImplementation(() => {
      selectCount += 1;
      return {
        from: () => ({
          where: selectCount === 1 ? whereOpen : whereBlock,
        }),
      };
    });

    const returning = vi.fn().mockResolvedValue([
      { id: 'pause-1', userId: 'u1', blockId: 'block-1', reason: 'busy' },
    ]);
    const values = vi.fn().mockReturnValue({ returning });
    const insert = vi.fn().mockReturnValue({ values });

    const service = new PlanService(
      { db: { select, insert } } as never,
      { resolveAppMode: vi.fn().mockResolvedValue('training') } as never,
    );

    const started = await service.startPause('u1', { reason: 'busy' });
    expect(started.appMode).toBe('jeda');
    expect(started.pause.id).toBe('pause-1');
  });

  it('runs daily cron transitions and excludes paused users from missed confirmation', async () => {
    const activePast = [
      { id: 'b1', eventDate: '2026-03-01', recoveryEndDate: null },
    ];
    const recoveryExpired = [{ id: 'b2' }];
    const pausedUsers = [{ userId: 'u-paused' }];
    const activeBlocks = [{ id: 'b-active' }];
    const markedSessions = [{ id: 's1' }, { id: 's2' }];

    let selectStep = 0;
    const select = vi.fn().mockImplementation(() => {
      selectStep += 1;
      if (selectStep === 1) {
        return { from: () => ({ where: vi.fn().mockResolvedValue(activePast) }) };
      }
      if (selectStep === 2) {
        return { from: () => ({ where: vi.fn().mockResolvedValue(pausedUsers) }) };
      }
      return { from: () => ({ where: vi.fn().mockResolvedValue(activeBlocks) }) };
    });

    let updateStep = 0;
    const update = vi.fn().mockImplementation(() => {
      updateStep += 1;
      if (updateStep === 1) {
        // active -> recovery
        return {
          set: () => ({ where: vi.fn().mockResolvedValue(undefined) }),
        };
      }
      if (updateStep === 2) {
        // recovery -> completed
        return {
          set: () => ({
            where: () => ({
              returning: vi.fn().mockResolvedValue(recoveryExpired),
            }),
          }),
        };
      }
      // needs_confirmation
      return {
        set: () => ({
          where: () => ({
            returning: vi.fn().mockResolvedValue(markedSessions),
          }),
        }),
      };
    });

    const service = new PlanService(
      { db: { select, update } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    const res = await service.runDailyCron('2026-03-10');
    expect(res).toEqual({
      date: '2026-03-10',
      blocksToRecovery: 1,
      blocksToCompleted: 1,
      sessionsMarkedNeedsConfirmation: 2,
    });
  });

  it('converts UTC timestamps to WIB calendar dates (UTC+7)', () => {
    // 2026-12-07 22:30 UTC == 2026-12-08 05:30 WIB
    expect(toWibDateString(new Date('2026-12-07T22:30:00Z'))).toBe('2026-12-08');
  });

  it('rejects resolveMissedSession for rest or already-completed sessions', async () => {
    const restSession = {
      id: '11111111-1111-1111-1111-111111111111',
      sessionType: 'rest',
      status: 'scheduled',
      linkedActivityId: null,
    };
    const completedSession = {
      id: '22222222-2222-2222-2222-222222222222',
      sessionType: 'threshold',
      status: 'completed',
      linkedActivityId: '33333333-3333-3333-3333-333333333333',
    };

    let call = 0;
    const select = vi.fn().mockImplementation(() => {
      call += 1;
      const row = call === 1 ? restSession : completedSession;
      return {
        from: () => ({
          where: () => ({
            limit: vi.fn().mockResolvedValue([row]),
          }),
        }),
      };
    });

    const service = new PlanService(
      { db: { select } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    await expect(
      service.resolveMissedSession('u1', restSession.id, 'skip'),
    ).rejects.toThrow(BadRequestException);
    await expect(
      service.resolveMissedSession('u1', completedSession.id, 'shift'),
    ).rejects.toThrow(BadRequestException);
  });

  it('soft-cancels active block into mode free without modifying linked activities', async () => {
    const select = vi.fn().mockReturnValue({
      from: () => ({
        where: () => ({
          limit: vi
            .fn()
            .mockResolvedValue([{ id: 'block-active', status: 'active' }]),
        }),
      }),
    });

    const updatedTables: unknown[] = [];
    const setPayloads: Array<Record<string, unknown>> = [];
    let updateStep = 0;

    const update = vi.fn().mockImplementation((table: unknown) => {
      updatedTables.push(table);
      return {
        set: (payload: Record<string, unknown>) => {
          setPayloads.push(payload);
          updateStep += 1;
          if (updateStep === 1) {
            return {
              where: vi.fn().mockResolvedValue(undefined),
            };
          }
          return {
            where: () => ({
              returning: vi.fn().mockResolvedValue([]),
            }),
          };
        },
      };
    });

    const del = vi.fn();
    const tx = { select, update, delete: del };
    const transaction = vi.fn(async (cb: (t: typeof tx) => Promise<unknown>) =>
      cb(tx),
    );

    const service = new PlanService(
      { db: { transaction } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    const result = await service.cancelCurrentPlan('u1');

    expect(result).toEqual({
      mode: 'free',
      cancelledBlockId: 'block-active',
      closedPauseCount: 0,
    });
    expect(updatedTables).toEqual([trainingBlocks, pausePeriods]);
    expect(setPayloads[0]).toEqual({ status: 'cancelled' });
    expect(setPayloads[1].endedAt).toBeInstanceOf(Date);
    expect(del).not.toHaveBeenCalled();
  });

  it('cancels recovery block and closes active pause periods', async () => {
    const select = vi.fn().mockReturnValue({
      from: () => ({
        where: () => ({
          limit: vi
            .fn()
            .mockResolvedValue([
              { id: 'block-recovery', status: 'recovery' },
            ]),
        }),
      }),
    });

    const setPayloads: Array<Record<string, unknown>> = [];
    let updateStep = 0;

    const update = vi.fn().mockImplementation(() => ({
      set: (payload: Record<string, unknown>) => {
        setPayloads.push(payload);
        updateStep += 1;
        if (updateStep === 1) {
          return {
            where: vi.fn().mockResolvedValue(undefined),
          };
        }
        return {
          where: () => ({
            returning: vi.fn().mockResolvedValue([{ id: 'pause-open-1' }]),
          }),
        };
      },
    }));

    const tx = { select, update };
    const transaction = vi.fn(async (cb: (t: typeof tx) => Promise<unknown>) =>
      cb(tx),
    );

    const service = new PlanService(
      { db: { transaction } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    const result = await service.cancelCurrentPlan('u1');

    expect(result).toEqual({
      mode: 'free',
      cancelledBlockId: 'block-recovery',
      closedPauseCount: 1,
    });
    expect(setPayloads[0]).toEqual({ status: 'cancelled' });
    expect(setPayloads[1].endedAt).toBeInstanceOf(Date);
  });

  it('throws NotFoundException on cancelCurrentPlan when no active or recovery block exists', async () => {
    const select = vi.fn().mockReturnValue({
      from: () => ({
        where: () => ({
          limit: vi.fn().mockResolvedValue([]),
        }),
      }),
    });
    const update = vi.fn();

    const tx = { select, update };
    const transaction = vi.fn(async (cb: (t: typeof tx) => Promise<unknown>) =>
      cb(tx),
    );

    const service = new PlanService(
      { db: { transaction } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    await expect(service.cancelCurrentPlan('u1')).rejects.toThrow(
      NotFoundException,
    );
    expect(update).not.toHaveBeenCalled();
  });

  it('excludes cancelled training blocks when listing races', async () => {
    const capturedWheres: unknown[] = [];
    const orderBy = vi.fn().mockResolvedValue([]);
    const where = vi.fn().mockImplementation((cond: unknown) => {
      capturedWheres.push(cond);
      return { orderBy };
    });
    const select = vi.fn().mockReturnValue({
      from: () => ({ where }),
    });

    const service = new PlanService(
      { db: { select } } as never,
      { resolveAppMode: vi.fn() } as never,
    );

    const res = await service.listRaces('u1');
    expect(res).toEqual({ items: [] });

    const compiled = new PgDialect().sqlToQuery(capturedWheres[0] as never);
    expect(compiled.sql).toContain('<>');
    expect(compiled.params).toContain('cancelled');
  });
});
