import { describe, expect, it } from 'vitest';
import { computeAutoShift } from './auto-shift';
import { ShiftableSession } from './types';

function makeSession(
  overrides: Partial<ShiftableSession> & { id: string; scheduledDate: string },
): ShiftableSession {
  return {
    phase: 'build',
    sessionType: 'easy',
    title: 'Easy Run',
    targetDistanceM: 8000,
    targetDurationSec: 2700,
    targetPaceMinSec: 330,
    targetPaceMaxSec: 360,
    targetHrMin: 130,
    targetHrMax: 150,
    targetLoad: 45,
    segments: null,
    notes: null,
    status: 'scheduled',
    linkedActivityId: null,
    ...overrides,
  };
}

describe('Plan Engine — auto-shift', () => {
  it('shifts a missed threshold session to the nearest safe slot without back-to-back quality', () => {
    const sessions: ShiftableSession[] = [
      makeSession({
        id: 's1',
        scheduledDate: '2026-02-02', // Mon - missed threshold
        sessionType: 'threshold',
        title: 'Threshold Cruise',
        targetDistanceM: 10_000,
        status: 'needs_confirmation',
      }),
      makeSession({
        id: 's2',
        scheduledDate: '2026-02-03', // Tue - easy, next to Wed interval -> NOT safe!
        sessionType: 'easy',
      }),
      makeSession({
        id: 's3',
        scheduledDate: '2026-02-04', // Wed - interval (quality)
        sessionType: 'interval',
        title: 'VO2max',
        targetDistanceM: 9000,
      }),
      makeSession({
        id: 's4',
        scheduledDate: '2026-02-05', // Thu - easy, next to Wed interval -> NOT safe!
        sessionType: 'easy',
      }),
      makeSession({
        id: 's5',
        scheduledDate: '2026-02-06', // Fri - rest, between Thu easy & Sat easy -> SAFE!
        sessionType: 'rest',
        title: 'Rest',
        targetDistanceM: null,
        targetDurationSec: null,
      }),
      makeSession({
        id: 's6',
        scheduledDate: '2026-02-07', // Sat - easy
        sessionType: 'easy',
      }),
      makeSession({
        id: 's7',
        scheduledDate: '2026-02-08', // Sun - long
        sessionType: 'long',
        targetDistanceM: 18_000,
      }),
    ];

    const res = computeAutoShift(sessions, 's1', '2026-02-03');
    expect(res.shifted).toBe(true);
    expect(res.shiftedToDate).toBe('2026-02-06');
    expect(res.targetSessionId).toBe('s5');

    const oldMissed = res.updatedSessions.find((s) => s.id === 's1');
    const newTarget = res.updatedSessions.find((s) => s.id === 's5');
    expect(oldMissed?.status).toBe('shifted');
    expect(newTarget?.sessionType).toBe('threshold');
    expect(newTarget?.title).toBe('Threshold Cruise');
  });

  it('returns shifted=false when no safe slot exists before race day', () => {
    const sessions: ShiftableSession[] = [
      makeSession({
        id: 's1',
        scheduledDate: '2026-02-06',
        sessionType: 'threshold',
        status: 'needs_confirmation',
      }),
      makeSession({
        id: 's2',
        scheduledDate: '2026-02-07',
        sessionType: 'race',
      }),
    ];

    const res = computeAutoShift(sessions, 's1', '2026-02-07');
    expect(res.shifted).toBe(false);
    expect(res.targetSessionId).toBeNull();
  });

  it('rejects missing/rest/race sessions and trims neighbor easy sessions when adding load', () => {
    const sessions: ShiftableSession[] = [
      makeSession({
        id: 's-rest',
        scheduledDate: '2026-02-01',
        sessionType: 'rest',
      }),
      makeSession({
        id: 's-race',
        scheduledDate: '2026-02-10',
        sessionType: 'race',
      }),
      makeSession({
        id: 's-thr',
        scheduledDate: '2026-02-02',
        sessionType: 'threshold',
        targetDistanceM: 12_000,
        notes: 'Pace target',
        status: 'needs_confirmation',
      }),
      makeSession({
        id: 's-slot',
        scheduledDate: '2026-02-04',
        sessionType: 'rest',
        targetDistanceM: null,
        targetDurationSec: null,
      }),
      makeSession({
        id: 's-easy',
        scheduledDate: '2026-02-05',
        sessionType: 'easy',
        targetDistanceM: 10_000,
        targetDurationSec: 3600,
        targetLoad: 60,
      }),
    ];

    expect(computeAutoShift(sessions, 'missing-id', '2026-02-03').shifted).toBe(false);
    expect(computeAutoShift(sessions, 's-rest', '2026-02-03').shifted).toBe(false);
    expect(computeAutoShift(sessions, 's-race', '2026-02-03').shifted).toBe(false);

    const shifted = computeAutoShift(sessions, 's-thr', '2026-02-03');
    expect(shifted.shifted).toBe(true);
    expect(shifted.shiftedToDate).toBe('2026-02-04');
    const trimmedEasy = shifted.updatedSessions.find((s) => s.id === 's-easy');
    expect(trimmedEasy?.targetDistanceM).toBe(3000);
    expect(trimmedEasy?.targetDurationSec).toBe(1080);
  });
});
