import { describe, expect, it, vi } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import { syncJobs, userTrainingSettings } from '../../database/schema';
import { MetricsService } from '../metrics/metrics.service';
import { ProfileService } from './profile.service';

describe('ProfileService', () => {
  it('returns settings with resolvedZones and triggers recalculation job only when zone fields change', async () => {
    const settingsStore: Array<Record<string, unknown>> = [
      {
        userId: 'u1',
        zoneModel: 'hr_zones',
        thresholdPaceSec: 300,
        lthr: 170,
        hrMax: 190,
        vdot: null,
        targetRaceDistanceM: null,
        targetRaceTimeSec: null,
        theme: 'dark',
        homeTilePrefs: null,
        updatedAt: new Date(),
      },
    ];
    const jobsStore: Array<Record<string, unknown>> = [];

    const db = {
      select: () => ({
        from: () => ({
          where: () => ({
            limit: () => Promise.resolve(settingsStore),
          }),
        }),
      }),
      insert: (table: unknown) => ({
        values: (vals: Record<string, unknown>) => ({
          onConflictDoNothing: () => Promise.resolve(),
          returning: () => {
            if (table === syncJobs) {
              const created = { id: 'recalc-job-1', ...vals };
              jobsStore.push(created);
              return Promise.resolve([{ id: created.id }]);
            }
            return Promise.resolve([]);
          },
        }),
      }),
      update: (table: unknown) => ({
        set: (patch: Record<string, unknown>) => ({
          where: () => ({
            returning: () => {
              if (table === userTrainingSettings) {
                Object.assign(settingsStore[0], patch);
                return Promise.resolve([settingsStore[0]]);
              }
              return Promise.resolve([]);
            },
          }),
        }),
      }),
    };

    const runRecalcMock = vi.fn(async () => undefined);
    const metricsService = {
      loadUserMetricsConfig: async () => ({
        zoneModel: settingsStore[0].zoneModel,
        thresholdPaceSec: settingsStore[0].thresholdPaceSec,
        lthr: settingsStore[0].lthr,
        hrMax: settingsStore[0].hrMax,
        vdot: settingsStore[0].vdot ? Number(settingsStore[0].vdot) : null,
      }),
      runRecalculationJob: runRecalcMock,
    } as unknown as MetricsService;

    const service = new ProfileService(
      { db } as unknown as DatabaseService,
      metricsService,
    );

    const initial = await service.getSettings('u1');
    expect(initial.settings.zoneModel).toBe('hr_zones');
    expect(initial.resolvedZones.thresholdPaceSec).toBe(300);

    // Changing only theme should NOT trigger recalculation job
    const themeOnly = await service.updateSettings('u1', { theme: 'light' });
    expect(themeOnly.settings.theme).toBe('light');
    expect(themeOnly.settings.weeklyTargetDistanceM).toBeNull();
    expect(themeOnly.recalculationJobId).toBeNull();
    expect(runRecalcMock).not.toHaveBeenCalled();

    // Changing only weeklyTargetDistanceM should persist without triggering recalculation
    const weeklyTargetOnly = await service.updateSettings('u1', {
      weeklyTargetDistanceM: 30000,
    });
    expect(weeklyTargetOnly.settings.weeklyTargetDistanceM).toBe(30000);
    expect(weeklyTargetOnly.recalculationJobId).toBeNull();
    expect(runRecalcMock).not.toHaveBeenCalled();

    // Changing thresholdPaceSec (float rounded to int) SHOULD trigger recalculation job
    const thresholdUpdated = await service.updateSettings('u1', {
      thresholdPaceSec: 279.6,
      vdot: 50.25,
    });
    expect(thresholdUpdated.settings.thresholdPaceSec).toBe(280);
    expect(thresholdUpdated.settings.vdot).toBe(50.25);
    expect(thresholdUpdated.recalculationJobId).toBe('recalc-job-1');
    expect(runRecalcMock).toHaveBeenCalledWith('u1', 'recalc-job-1');
  });

  it('creates default settings row with zoneModel hr_zones when none exists', async () => {
    const settingsStore: Array<Record<string, unknown>> = [];

    const db = {
      select: () => ({
        from: () => ({
          where: () => ({
            limit: () => Promise.resolve(settingsStore),
          }),
        }),
      }),
      insert: (table: unknown) => ({
        values: (vals: Record<string, unknown>) => ({
          onConflictDoNothing: () => {
            if (table === userTrainingSettings && settingsStore.length === 0) {
              settingsStore.push({
                userId: vals.userId,
                zoneModel: vals.zoneModel,
                thresholdPaceSec: null,
                lthr: null,
                hrMax: null,
                vdot: null,
                targetRaceDistanceM: null,
                targetRaceTimeSec: null,
                weeklyTargetDistanceM: null,
                theme: vals.theme ?? 'dark',
                homeTilePrefs: null,
                updatedAt: new Date(),
              });
            }
            return Promise.resolve();
          },
        }),
      }),
    };

    const metricsService = {
      loadUserMetricsConfig: async () => ({
        zoneModel: settingsStore[0]?.zoneModel ?? 'hr_zones',
        thresholdPaceSec: null,
        lthr: null,
        hrMax: null,
        vdot: null,
      }),
      runRecalculationJob: vi.fn(),
    } as unknown as MetricsService;

    const service = new ProfileService(
      { db } as unknown as DatabaseService,
      metricsService,
    );

    const created = await service.getSettings('new-user');
    expect(created.settings.zoneModel).toBe('hr_zones');
    expect(settingsStore[0]?.zoneModel).toBe('hr_zones');
  });
});
