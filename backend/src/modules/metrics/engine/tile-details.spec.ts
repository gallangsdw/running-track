import { describe, expect, it } from 'vitest';
import {
  BuildHomeTileDetailsInput,
  buildHomeTileDetails,
} from './tile-details';

function makeBaseInput(
  overrides?: Partial<BuildHomeTileDetailsInput>,
): BuildHomeTileDetailsInput {
  return {
    recovery: {
      recoveryHours: 18,
      latestActivityId: 'act-1',
      latestActivityTitle: 'Threshold 10 km',
      latestLoad: 78,
      z4PlusZ5Min: 24.5,
      hrDriftPct: 6.2,
      nextDaySleepScore: 82,
      hoursElapsed: 4.2,
      ...overrides?.recovery,
    },
    readiness: {
      score: 72,
      status: 'cukup',
      tsb: -4.5,
      sleepScore: 82,
      rhrToday: 52,
      rhr14DayHistory: [50, 51, 51, 52],
      ...overrides?.readiness,
    },
    trainingLoad: {
      todayLoad: 48,
      atl: 52.4,
      ctl: 47.9,
      tsb: -4.5,
      ...overrides?.trainingLoad,
    },
    sleep: {
      score: 82,
      sleepSec: 26700,
      date: '2026-12-13',
      ...overrides?.sleep,
    },
  };
}

describe('buildHomeTileDetails', () => {
  it('computes recovery baseHours, sleepModifierPct (-10 / 0 / +15), and all 5 insight branches', () => {
    // 1. >= 12 && < 24 hours + nextDaySleepScore >= 80 (-10%)
    const res18 = buildHomeTileDetails(makeBaseInput());
    expect(res18.recovery.sleepModifierPct).toBe(-10);
    expect(res18.recovery.baseHours).toBe(41.2); // 6 + 0.35*78 + 0.25*24.5 + (6.2-5)*1.5 = 41.225 -> 41.2
    expect(res18.recovery.hoursElapsed).toBe(4.2);
    expect(res18.recovery.insight).toBe(
      'Tubuh masih dalam fase pemulihan (±18 jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif.',
    );

    // 2. latestActivityId === null
    const noAct = buildHomeTileDetails(
      makeBaseInput({
        recovery: {
          recoveryHours: 0,
          latestActivityId: null,
          latestActivityTitle: null,
          latestLoad: null,
          z4PlusZ5Min: null,
          hrDriftPct: null,
          nextDaySleepScore: null,
          hoursElapsed: null,
        },
      }),
    );
    expect(noAct.recovery.baseHours).toBe(0);
    expect(noAct.recovery.sleepModifierPct).toBe(0);
    expect(noAct.recovery.insight).toBe(
      'Belum ada aktivitas lari tercatat. Mulai lari ringan untuk melihat estimasi waktu pulih.',
    );

    // 3. <= 0.5h + neutral sleep (0%)
    const recovered = buildHomeTileDetails(
      makeBaseInput({
        recovery: {
          recoveryHours: 0.4,
          latestActivityId: 'act-2',
          latestActivityTitle: 'Easy 5 km',
          latestLoad: 30,
          z4PlusZ5Min: 0,
          hrDriftPct: 2,
          nextDaySleepScore: 70,
          hoursElapsed: 18,
        },
      }),
    );
    expect(recovered.recovery.sleepModifierPct).toBe(0);
    expect(recovered.recovery.insight).toBe(
      'Pemulihan penuh tercapai. Kamu siap menjalani sesi latihan berkualitas atau intensitas sesuai jadwal.',
    );

    // 4. < 12h + poor sleep (+15%)
    const light = buildHomeTileDetails(
      makeBaseInput({
        recovery: {
          recoveryHours: 8.6,
          latestActivityId: 'act-3',
          latestActivityTitle: 'Steady 8 km',
          latestLoad: 50,
          z4PlusZ5Min: 5,
          hrDriftPct: 4,
          nextDaySleepScore: 55,
          hoursElapsed: 12,
        },
      }),
    );
    expect(light.recovery.sleepModifierPct).toBe(15);
    expect(light.recovery.insight).toBe(
      'Sisa pemulihan ringan (±9 jam). Lari santai Z1–Z2 sudah aman dilakukan hari ini.',
    );

    // 5. >= 24h
    const heavy = buildHomeTileDetails(
      makeBaseInput({
        recovery: {
          recoveryHours: 27.3,
          latestActivityId: 'act-4',
          latestActivityTitle: 'Long Run 24 km',
          latestLoad: 120,
          z4PlusZ5Min: 30,
          hrDriftPct: 8,
          nextDaySleepScore: null,
          hoursElapsed: 2,
        },
      }),
    );
    expect(heavy.recovery.sleepModifierPct).toBe(0);
    expect(heavy.recovery.insight).toBe(
      'Beban lari terakhir masih terasa (±27 jam). Disarankan istirahat atau lari sangat ringan Z1–Z2.',
    );
  });

  it('normalizes readiness weightsUsed to sum to 100 across all missing-data combinations and emits all 4 insights', () => {
    // All 3 components present -> 40/30/30, redistributed = false
    const full = buildHomeTileDetails(makeBaseInput());
    expect(full.readiness.weightsUsed).toEqual({ tsb: 40, sleep: 30, rhr: 30 });
    expect(full.readiness.redistributed).toBe(false);
    expect(full.readiness.rhrBaseline14d).toBe(51);
    expect(full.readiness.rhrDelta).toBe(1);
    expect(full.readiness.rhrScore).toBe(79);
    expect(full.readiness.tsbScore).toBe(42.8);
    expect(full.readiness.insight).toBe(
      'Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini.',
    );

    // Missing RHR -> 57/43/0, redistributed = true
    const noRhr = buildHomeTileDetails(
      makeBaseInput({
        readiness: {
          score: 82,
          status: 'optimal',
          tsb: 5,
          sleepScore: 88,
          rhrToday: null,
          rhr14DayHistory: [],
        },
      }),
    );
    expect(noRhr.readiness.weightsUsed).toEqual({ tsb: 57, sleep: 43, rhr: 0 });
    expect(
      noRhr.readiness.weightsUsed.tsb +
        noRhr.readiness.weightsUsed.sleep +
        noRhr.readiness.weightsUsed.rhr,
    ).toBe(100);
    expect(noRhr.readiness.redistributed).toBe(true);
    expect(noRhr.readiness.rhrScore).toBeNull();
    expect(noRhr.readiness.insight).toBe(
      'Kesiapan optimal. Tubuh berada dalam kondisi baik untuk sesi berkualitas seperti Threshold atau Long Run.',
    );

    // Missing Sleep -> 57/0/43, redistributed = true
    const noSleep = buildHomeTileDetails(
      makeBaseInput({
        readiness: {
          score: 42,
          status: 'perlu_pulih',
          tsb: -15,
          sleepScore: null,
          rhrToday: 58,
          rhr14DayHistory: [50],
        },
      }),
    );
    expect(noSleep.readiness.weightsUsed).toEqual({ tsb: 57, sleep: 0, rhr: 43 });
    expect(
      noSleep.readiness.weightsUsed.tsb +
        noSleep.readiness.weightsUsed.sleep +
        noSleep.readiness.weightsUsed.rhr,
    ).toBe(100);
    expect(noSleep.readiness.redistributed).toBe(true);
    expect(noSleep.readiness.insight).toBe(
      'Kesiapan menurun. Prioritaskan istirahat, tidur cukup, atau lari pemulihan sangat ringan.',
    );

    // Missing both Sleep and RHR -> 100/0/0, score = null
    const empty = buildHomeTileDetails(
      makeBaseInput({
        readiness: {
          score: null,
          status: null,
          tsb: 0,
          sleepScore: null,
          rhrToday: null,
          rhr14DayHistory: [],
        },
      }),
    );
    expect(empty.readiness.weightsUsed).toEqual({ tsb: 100, sleep: 0, rhr: 0 });
    expect(empty.readiness.redistributed).toBe(true);
    expect(empty.readiness.insight).toBe(
      'Data kesiapan belum tersedia. Hubungkan atau sinkronkan data latihan dan wellness terbaru.',
    );
  });

  it('computes trainingLoad ratio, formStatus, and all 5 insight branches', () => {
    const empty = buildHomeTileDetails(
      makeBaseInput({
        trainingLoad: { todayLoad: 0, atl: 0, ctl: 0, tsb: 0 },
      }),
    );
    expect(empty.trainingLoad.loadRatio).toBeNull();
    expect(empty.trainingLoad.formStatus).toBe('optimal');
    expect(empty.trainingLoad.insight).toBe(
      'Belum ada beban latihan tercatat dalam 7 hari terakhir. Mulailah dengan volume ringan yang konsisten.',
    );

    const restDay = buildHomeTileDetails(
      makeBaseInput({
        trainingLoad: { todayLoad: 0, atl: 45.2, ctl: 58, tsb: 12.8 },
      }),
    );
    expect(restDay.trainingLoad.formStatus).toBe('segar');
    expect(restDay.trainingLoad.loadRatio).toBe(0);
    expect(restDay.trainingLoad.insight).toBe(
      'Belum ada beban latihan hari ini. Rata-rata beban 7 hari (ATL) saat ini 45 dengan form Segar.',
    );

    const spike = buildHomeTileDetails(
      makeBaseInput({
        trainingLoad: { todayLoad: 90, atl: 50, ctl: 38, tsb: -12 },
      }),
    );
    expect(spike.trainingLoad.formStatus).toBe('lelah');
    expect(spike.trainingLoad.loadRatio).toBe(1.8);
    expect(spike.trainingLoad.insight).toBe(
      'Beban hari ini (90) jauh di atas rata-rata 7 hari (ATL 50). Pastikan pemulihan cukup sebelum sesi berat berikutnya.',
    );

    const balanced = buildHomeTileDetails(makeBaseInput());
    expect(balanced.trainingLoad.loadRatio).toBe(0.92);
    expect(balanced.trainingLoad.insight).toBe(
      'Beban hari ini (48) seimbang dengan rata-rata 7 hari (ATL 52), menjaga ritme latihan tetap stabil.',
    );

    const light = buildHomeTileDetails(
      makeBaseInput({
        trainingLoad: { todayLoad: 25, atl: 50, ctl: 48, tsb: -2 },
      }),
    );
    expect(light.trainingLoad.loadRatio).toBe(0.5);
    expect(light.trainingLoad.insight).toBe(
      'Beban hari ini (25) lebih ringan dari rata-rata 7 hari (ATL 50), membantu menurunkan kelelahan.',
    );
  });

  it('computes sleep source, recoveryEffectLabel, and all 4 insight branches', () => {
    const nullSleep = buildHomeTileDetails(
      makeBaseInput({
        sleep: { score: null, sleepSec: null, date: null },
      }),
    );
    expect(nullSleep.sleep.source).toBeNull();
    expect(nullSleep.sleep.recoveryEffectLabel).toBe('Belum tersedia');
    expect(nullSleep.sleep.insight).toBe(
      'Data tidur terbaru belum masuk dari Huawei Health ke Intervals.icu. Pastikan sinkronisasi pagi sudah berjalan.',
    );

    const goodSleep = buildHomeTileDetails(makeBaseInput());
    expect(goodSleep.sleep.source).toBe('intervals_icu');
    expect(goodSleep.sleep.recoveryEffectLabel).toBe('Mempercepat pulih (-10%)');
    expect(goodSleep.sleep.insight).toBe(
      'Kualitas tidur sangat baik (82). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan.',
    );

    const okSleep = buildHomeTileDetails(
      makeBaseInput({
        sleep: { score: 68, sleepSec: 23400, date: '2026-12-13' },
      }),
    );
    expect(okSleep.sleep.recoveryEffectLabel).toBe('Netral (0%)');
    expect(okSleep.sleep.insight).toBe(
      'Kualitas tidur cukup (68). Tidak menambah beban pemulihan, namun jaga konsistensi durasi tidur malam ini.',
    );

    const poorSleep = buildHomeTileDetails(
      makeBaseInput({
        sleep: { score: 54, sleepSec: 18000, date: '2026-12-13' },
      }),
    );
    expect(poorSleep.sleep.recoveryEffectLabel).toBe('Memperlambat pulih (+15%)');
    expect(poorSleep.sleep.insight).toBe(
      'Kualitas tidur kurang optimal (54). Menambah estimasi waktu pulih (+15%) — pertimbangkan intensitas lebih ringan hari ini.',
    );
  });
});
