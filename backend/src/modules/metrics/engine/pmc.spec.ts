import { describe, expect, it } from 'vitest';
import { computePmcSeries, getFormStatus } from './pmc';

describe('pmc', () => {
  it('computes daily CTL, ATL, TSB including rest days with Load = 0', () => {
    const series = computePmcSeries([
      { date: '2026-11-01', load: 100 },
      { date: '2026-11-03', load: 80 },
    ]);

    expect(series).toHaveLength(3);

    // Day 1: CTL_0=0, ATL_0=0, TSB_1=0, Load=100
    expect(series[0].date).toBe('2026-11-01');
    expect(series[0].ctlBefore).toBe(0);
    expect(series[0].atlBefore).toBe(0);
    expect(series[0].tsb).toBe(0);
    expect(series[0].ctl).toBeCloseTo(100 / 42, 2);
    expect(series[0].atl).toBeCloseTo(100 / 7, 2);

    // Day 2 (rest day, Load=0): ATL decays faster than CTL
    expect(series[1].date).toBe('2026-11-02');
    expect(series[1].dailyLoad).toBe(0);
    expect(series[1].tsb).toBeCloseTo(series[0].ctl - series[0].atl, 1);
    expect(series[1].atl).toBeLessThan(series[0].atl);

    // Day 3: Load = 80
    expect(series[2].date).toBe('2026-11-03');
    expect(series[2].dailyLoad).toBe(80);
  });

  it('aggregates multiple runs on the same day and classifies form status', () => {
    const series = computePmcSeries([
      { date: '2026-11-01', load: 45 },
      { date: '2026-11-01', load: 35 },
    ]);
    expect(series).toHaveLength(1);
    expect(series[0].dailyLoad).toBe(80);

    expect(getFormStatus(12).status).toBe('segar');
    expect(getFormStatus(0).status).toBe('optimal');
    expect(getFormStatus(-10).status).toBe('optimal');
    expect(getFormStatus(-15).status).toBe('lelah');
  });

  it('returns empty array when no dates provided', () => {
    expect(computePmcSeries([])).toEqual([]);
  });
});
