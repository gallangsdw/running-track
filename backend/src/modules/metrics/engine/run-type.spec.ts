import { describe, expect, it } from 'vitest';
import {
  formatFallbackActivityTitle,
  isGenericActivityTitle,
  resolveRunTypeAndTitle,
  resolveRunTypeLabel,
} from './run-type';

describe('resolveRunTypeAndTitle (TRD §4.4)', () => {
  it('maps linked planned_sessions directly with priority over zone metrics', () => {
    const cases: Array<[string, string]> = [
      ['race', 'Race'],
      ['interval', 'Interval'],
      ['threshold', 'Threshold'],
      ['long', 'Long Run'],
      ['easy', 'Easy'],
    ];

    for (const [sessionType, expectedLabel] of cases) {
      const result = resolveRunTypeAndTitle({
        matchStatus: 'linked',
        plannedSessionType: sessionType,
        plannedSessionTitle: 'Sesi Rencana Pagi',
        storedTitle: 'Morning Run',
        distanceM: 5000,
        movingSec: 1500,
        zoneSeconds: { z1: 1500, z2: 0, z3: 0, z4: 0, z5: 0 },
      });
      expect(result.runTypeLabel).toBe(expectedLabel);
      expect(result.title).toBe('Sesi Rencana Pagi');
    }
  });

  it('respects user-edited storedTitle even when activity is linked', () => {
    const result = resolveRunTypeAndTitle({
      matchStatus: 'linked',
      plannedSessionType: 'threshold',
      plannedSessionTitle: 'Threshold 10K',
      storedTitle: 'GBK Tempo Bareng Komunitas',
      distanceM: 10000,
      movingSec: 2900,
    });
    expect(result.runTypeLabel).toBe('Threshold');
    expect(result.title).toBe('GBK Tempo Bareng Komunitas');
  });

  it('detects Interval via Z5 share >= 12% or >= 180s Z5 + high lap pace CV', () => {
    expect(
      resolveRunTypeLabel({
        distanceM: 8000,
        movingSec: 2400,
        zoneSeconds: { z1: 600, z2: 1200, z3: 200, z4: 100, z5: 300 },
      }),
    ).toBe('Interval');

    expect(
      resolveRunTypeLabel({
        distanceM: 8000,
        movingSec: 3000,
        zoneSeconds: { z1: 900, z2: 1600, z3: 200, z4: 100, z5: 200 },
        lapAvgPacesSec: [220, 360, 215, 370, 225, 365],
      }),
    ).toBe('Interval');
  });

  it('detects Threshold when (Z4+Z5)/T >= 25% or Z4 >= 720s', () => {
    expect(
      resolveRunTypeLabel({
        distanceM: 10000,
        movingSec: 2800,
        zoneSeconds: { z1: 400, z2: 1500, z3: 200, z4: 700, z5: 0 },
      }),
    ).toBe('Threshold');

    expect(
      resolveRunTypeLabel({
        distanceM: 12000,
        movingSec: 3600,
        zoneSeconds: { z1: 800, z2: 1800, z3: 250, z4: 750, z5: 0 },
      }),
    ).toBe('Threshold');
  });

  it('detects Tempo when (Z3+Z4)/T >= 45%, Z3/T >= 30%, and (Z3+Z4) >= 900s', () => {
    expect(
      resolveRunTypeLabel({
        distanceM: 8000,
        movingSec: 2400,
        zoneSeconds: { z1: 200, z2: 900, z3: 1000, z4: 300, z5: 0 },
      }),
    ).toBe('Tempo');
  });

  it('detects Long Run by max(14km, 1.35 * avg30d) or movingSec >= 5400s', () => {
    expect(
      resolveRunTypeAndTitle({
        distanceM: 15000,
        movingSec: 4800,
        avgRunDistance30dM: 9000,
        zoneSeconds: { z1: 500, z2: 4300, z3: 0, z4: 0, z5: 0 },
      }),
    ).toEqual({ runTypeLabel: 'Long Run', title: '15K' });

    expect(
      resolveRunTypeAndTitle({
        distanceM: 16000,
        movingSec: 5100,
        avgRunDistance30dM: 9000,
        zoneSeconds: { z1: 500, z2: 4600, z3: 0, z4: 0, z5: 0 },
      }),
    ).toEqual({ runTypeLabel: 'Long Run', title: 'Long run' });

    // Higher 30d average (13 km -> threshold 17.55 km) keeps 15 km under distance rule unless >= 5400s
    expect(
      resolveRunTypeLabel({
        distanceM: 15000,
        movingSec: 4500,
        avgRunDistance30dM: 13000,
        zoneSeconds: { z1: 500, z2: 4000, z3: 0, z4: 0, z5: 0 },
      }),
    ).toBe('Easy');

    expect(
      resolveRunTypeLabel({
        distanceM: 13500,
        movingSec: 5400,
        avgRunDistance30dM: 13000,
        zoneSeconds: { z1: 500, z2: 4900, z3: 0, z4: 0, z5: 0 },
      }),
    ).toBe('Long Run');
  });

  it('detects Recovery and defaults to Easy when criteria do not match or zones missing', () => {
    expect(
      resolveRunTypeAndTitle({
        storedTitle: 'Afternoon Run',
        distanceM: 4500,
        movingSec: 1800,
        rtss: 28,
        zoneSeconds: { z1: 1200, z2: 500, z3: 100, z4: 0, z5: 0 },
      }),
    ).toEqual({ runTypeLabel: 'Recovery', title: 'Recovery 4.5 km' });

    expect(
      resolveRunTypeAndTitle({
        storedTitle: 'Morning Run',
        distanceM: 6000,
        movingSec: 2100,
        rtss: 32,
        zoneSeconds: null,
      }),
    ).toEqual({ runTypeLabel: 'Easy', title: 'Easy 6.0 km' });
  });

  it('recognizes generic platform titles case-insensitively and preserves custom titles', () => {
    expect(isGenericActivityTitle('  Morning Run  ')).toBe(true);
    expect(isGenericActivityTitle('Lari')).toBe(true);
    expect(isGenericActivityTitle('')).toBe(true);
    expect(isGenericActivityTitle(null)).toBe(true);
    expect(isGenericActivityTitle('Track Tuesday 400m')).toBe(false);

    const custom = resolveRunTypeAndTitle({
      storedTitle: 'Track Tuesday 400m',
      distanceM: 8000,
      movingSec: 2400,
      zoneSeconds: null,
    });
    expect(custom).toEqual({ runTypeLabel: 'Easy', title: 'Track Tuesday 400m' });
  });

  it('formats fallback distance milestones without runTypeLabel prefix (5K, 10K, 15K, Half-Marathon, Marathon) plus Ultra and non-milestone ranges', () => {
    // 5K (4850 - 5300 m) and boundaries outside
    expect(formatFallbackActivityTitle('Easy', 4850)).toBe('5K');
    expect(formatFallbackActivityTitle('Interval', 5010)).toBe('5K');
    expect(formatFallbackActivityTitle('Recovery', 5300)).toBe('5K');
    expect(formatFallbackActivityTitle('Easy', 4849)).toBe('Easy 4.8 km');
    expect(formatFallbackActivityTitle('Easy', 5301)).toBe('Easy 5.3 km');

    // 10K (9750 - 10400 m)
    expect(formatFallbackActivityTitle('Threshold', 9750)).toBe('10K');
    expect(formatFallbackActivityTitle('Interval', 10000)).toBe('10K');
    expect(formatFallbackActivityTitle('Easy', 10400)).toBe('10K');

    // 15K (14700 - 15500 m)
    expect(formatFallbackActivityTitle('Long Run', 14700)).toBe('15K');
    expect(formatFallbackActivityTitle('Threshold', 15500)).toBe('15K');

    // Half-Marathon (20800 - 21700 m)
    expect(formatFallbackActivityTitle('Long Run', 20800)).toBe('Half-Marathon');
    expect(formatFallbackActivityTitle('Easy', 21100)).toBe('Half-Marathon');
    expect(formatFallbackActivityTitle('Race', 21100)).toBe('Half-Marathon');
    expect(formatFallbackActivityTitle('Interval', 21100)).toBe('Half-Marathon');
    expect(formatFallbackActivityTitle('Threshold', 21700)).toBe('Half-Marathon');
    expect(formatFallbackActivityTitle('Tempo', 21100)).toBe('Half-Marathon');

    // Marathon (41800 - 43200 m)
    expect(formatFallbackActivityTitle('Long Run', 41800)).toBe('Marathon');
    expect(formatFallbackActivityTitle('Race', 42195)).toBe('Marathon');
    expect(formatFallbackActivityTitle('Easy', 42500)).toBe('Marathon');
    expect(formatFallbackActivityTitle('Interval', 42195)).toBe('Marathon');
    expect(formatFallbackActivityTitle('Threshold', 43200)).toBe('Marathon');

    // Ultra (>= 45000 m)
    expect(formatFallbackActivityTitle('Long Run', 45000)).toBe('Ultra 45.0 km');
    expect(formatFallbackActivityTitle('Easy', 50250)).toBe('Ultra 50.3 km');

    // Non-milestone distances
    expect(formatFallbackActivityTitle('Tempo', 8000)).toBe('Tempo 8.0 km');
    expect(formatFallbackActivityTitle('Long Run', 16000)).toBe('Long run');
    expect(formatFallbackActivityTitle('Easy', 6000)).toBe('Easy 6.0 km');
    expect(formatFallbackActivityTitle('Recovery', 4500)).toBe('Recovery 4.5 km');
  });
});
