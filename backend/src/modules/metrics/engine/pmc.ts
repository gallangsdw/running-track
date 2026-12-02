import { DailyLoadPoint, FormStatus, PmcDay } from './types';

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

function addDaysUtc(dateStr: string, days: number): string {
  const ms = Date.parse(`${dateStr}T00:00:00Z`);
  return new Date(ms + days * 86_400_000).toISOString().slice(0, 10);
}

/**
 * Kurva Fitness (CTL), Fatigue (ATL), dan Form (TSB) harian:
 * CTL_d = CTL_{d-1} + (Load_d - CTL_{d-1}) / 42
 * ATL_d = ATL_{d-1} + (Load_d - ATL_{d-1}) / 7
 * TSB_d = CTL_{d-1} - ATL_{d-1}
 * Termasuk hari istirahat dengan Load_d = 0.
 */
export function computePmcSeries(
  dailyLoads: DailyLoadPoint[],
  options?: {
    startDate?: string;
    endDate?: string;
    initialCtl?: number;
    initialAtl?: number;
  },
): PmcDay[] {
  const loadMap = new Map<string, number>();
  let minDate = options?.startDate ?? '';
  let maxDate = options?.endDate ?? '';

  for (const point of dailyLoads) {
    const prev = loadMap.get(point.date) ?? 0;
    loadMap.set(point.date, prev + Math.max(0, point.load));
    if (!minDate || point.date < minDate) {
      minDate = point.date;
    }
    if (!maxDate || point.date > maxDate) {
      maxDate = point.date;
    }
  }

  if (!minDate || !maxDate || minDate > maxDate) {
    return [];
  }

  let ctl = options?.initialCtl ?? 0;
  let atl = options?.initialAtl ?? 0;
  const result: PmcDay[] = [];

  let cursor = minDate;
  while (cursor <= maxDate) {
    const dailyLoad = round2(loadMap.get(cursor) ?? 0);
    const ctlBefore = round2(ctl);
    const atlBefore = round2(atl);
    const tsb = round2(ctlBefore - atlBefore);

    ctl = ctl + (dailyLoad - ctl) / 42;
    atl = atl + (dailyLoad - atl) / 7;

    result.push({
      date: cursor,
      dailyLoad,
      ctlBefore,
      atlBefore,
      ctl: round2(ctl),
      atl: round2(atl),
      tsb,
    });

    cursor = addDaysUtc(cursor, 1);
  }

  return result;
}

export function getFormStatus(tsb: number): {
  status: FormStatus;
  label: string;
} {
  if (tsb > 10) {
    return { status: 'segar', label: 'Segar' };
  }
  if (tsb >= -10) {
    return { status: 'optimal', label: 'Optimal' };
  }
  return { status: 'lelah', label: 'Lelah' };
}
