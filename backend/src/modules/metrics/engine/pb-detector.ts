import { DetectedPb, PbBucket } from './types';

export const PB_BUCKETS: ReadonlyArray<{
  bucket: PbBucket;
  label: string;
  targetDistanceM: number;
}> = [
  { bucket: '1k', label: '1K', targetDistanceM: 1000 },
  { bucket: '5k', label: '5K', targetDistanceM: 5000 },
  { bucket: '10k', label: '10K', targetDistanceM: 10000 },
  { bucket: 'hm', label: 'Half Marathon', targetDistanceM: 21097.5 },
  { bucket: 'fm', label: 'Full Marathon', targetDistanceM: 42195 },
];

const MIN_REALISTIC_PACE_SEC_PER_KM = 120; // 2:00 /km (spike filter)

/**
 * Two-pointer sliding window O(N) di atas stream waktu & jarak kumulatif 1 detik
 * untuk mendeteksi segmen tercepat pada bucket 1K, 5K, 10K, HM, dan FM.
 */
export function detectPersonalBests(
  timeSec: number[],
  cumulativeDistanceM: number[],
): DetectedPb[] {
  const n = Math.min(timeSec.length, cumulativeDistanceM.length);
  if (n < 2) {
    return [];
  }

  const maxDist = cumulativeDistanceM[n - 1];
  const results: DetectedPb[] = [];

  for (const { bucket, targetDistanceM } of PB_BUCKETS) {
    if (maxDist < targetDistanceM) {
      continue;
    }

    let left = 0;
    let bestElapsed = Infinity;
    let bestStartSec = 0;
    let bestEndSec = 0;

    for (let right = 1; right < n; right += 1) {
      const distRight = cumulativeDistanceM[right];
      if (distRight < targetDistanceM) {
        continue;
      }

      while (
        left + 1 < right &&
        distRight - cumulativeDistanceM[left + 1] >= targetDistanceM
      ) {
        left += 1;
      }

      const spanDist = distRight - cumulativeDistanceM[left];
      if (spanDist < targetDistanceM) {
        continue;
      }

      // Interpolasi sub-detik bila titik kanan melewati tepat targetDistanceM
      let exactEndTime = timeSec[right];
      if (right > 0 && cumulativeDistanceM[right - 1] - cumulativeDistanceM[left] < targetDistanceM) {
        const prevDist = cumulativeDistanceM[right - 1] - cumulativeDistanceM[left];
        const segDist = distRight - cumulativeDistanceM[right - 1];
        if (segDist > 0) {
          const frac = (targetDistanceM - prevDist) / segDist;
          exactEndTime =
            timeSec[right - 1] +
            frac * (timeSec[right] - timeSec[right - 1]);
        }
      }

      const elapsed = exactEndTime - timeSec[left];
      const pacePerKm = elapsed / (targetDistanceM / 1000);
      if (elapsed > 0 && pacePerKm >= MIN_REALISTIC_PACE_SEC_PER_KM && elapsed < bestElapsed) {
        bestElapsed = elapsed;
        bestStartSec = timeSec[left];
        bestEndSec = Math.round(exactEndTime);
      }
    }

    if (Number.isFinite(bestElapsed)) {
      results.push({
        bucket,
        targetDistanceM,
        elapsedSec: Math.max(1, Math.round(bestElapsed)),
        startSec: bestStartSec,
        endSec: bestEndSec,
      });
    }
  }

  return results;
}
