import { describe, expect, it } from 'vitest';
import {
  buildColumnarStream,
  buildStreamPreview,
  isFuzzyDuplicate,
  isRunningSport,
  isStrengthSport,
  isSupportedSport,
  mapSportType,
  splitDateRanges,
} from './ingestion.utils';

describe('ingestion.utils', () => {
  it('detects fuzzy duplicates within 60 seconds and 2% distance tolerance', () => {
    const baseTime = new Date('2026-11-28T06:00:00Z');

    expect(
      isFuzzyDuplicate(
        { startedAt: new Date(baseTime.getTime() + 45_000), distanceM: 10_150 },
        { startedAt: baseTime, distanceM: 10_000 },
      ),
    ).toBe(true);

    // > 60s difference
    expect(
      isFuzzyDuplicate(
        { startedAt: new Date(baseTime.getTime() + 75_000), distanceM: 10_000 },
        { startedAt: baseTime, distanceM: 10_000 },
      ),
    ).toBe(false);

    // > 2% distance difference
    expect(
      isFuzzyDuplicate(
        { startedAt: new Date(baseTime.getTime() + 10_000), distanceM: 10_400 },
        { startedAt: baseTime, distanceM: 10_000 },
      ),
    ).toBe(false);
  });

  it('builds columnar streams and downsamples preview to 450 points', () => {
    const time = Array.from({ length: 1200 }, (_, i) => i);
    const velocity = Array.from({ length: 1200 }, () => 3.333);
    const heartrate = Array.from({ length: 1200 }, (_, i) => 140 + (i % 20));

    const columnar = buildColumnarStream({
      time,
      velocity,
      heartrate,
    });

    expect(columnar.v).toBe(1);
    expect(columnar.paceSec[0]).toBe(300);

    const preview = buildStreamPreview(columnar, 450);
    expect(preview.sampleCount).toBe(450);
    expect(preview.timeSec[0]).toBe(0);
    expect(preview.timeSec[449]).toBe(1199);
  });

  it('splits date ranges into 30-day chunks and maps running sports', () => {
    const chunks = splitDateRanges('2026-01-01', '2026-03-05', 30);
    expect(chunks).toEqual([
      { oldest: '2026-01-01', newest: '2026-01-30' },
      { oldest: '2026-01-31', newest: '2026-03-01' },
      { oldest: '2026-03-02', newest: '2026-03-05' },
    ]);

    expect(isRunningSport(mapSportType('Run'))).toBe(true);
    expect(isRunningSport(mapSportType('TrailRun'))).toBe(true);
    expect(isRunningSport(mapSportType('Ride'))).toBe(false);

    expect(mapSportType('WeightTraining')).toBe('Strength');
    expect(mapSportType('strength_training')).toBe('Strength');
    expect(isStrengthSport(mapSportType('WeightTraining'))).toBe(true);
    expect(isSupportedSport(mapSportType('WeightTraining'))).toBe(true);
    expect(isSupportedSport(mapSportType('Ride'))).toBe(false);
  });
});
