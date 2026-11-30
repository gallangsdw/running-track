import { describe, expect, it } from 'vitest';
import { detectPersonalBests } from './pb-detector';

describe('pb-detector', () => {
  it('detects fastest 1K and 5K segments via two-pointer sliding window', () => {
    // 6 km run:
    // km 0-2: 3.0 m/s (333.3 s/km) -> 2000m in 667s
    // km 2-3: 4.0 m/s (250 s/km) -> fastest 1K = 250s!
    // km 3-6: 3.333 m/s (300 s/km)
    const timeSec: number[] = [];
    const distM: number[] = [];
    let d = 0;
    let t = 0;

    for (let i = 0; i < 667; i += 1) {
      timeSec.push(t++);
      distM.push(d);
      d += 3.0;
    }
    for (let i = 0; i < 250; i += 1) {
      timeSec.push(t++);
      distM.push(d);
      d += 4.0;
    }
    for (let i = 0; i < 950; i += 1) {
      timeSec.push(t++);
      distM.push(d);
      d += 3.3333;
    }

    const pbs = detectPersonalBests(timeSec, distM);
    const pb1k = pbs.find((p) => p.bucket === '1k');
    const pb5k = pbs.find((p) => p.bucket === '5k');
    const pb10k = pbs.find((p) => p.bucket === '10k');

    expect(pb1k).toBeDefined();
    expect(pb1k!.elapsedSec).toBe(250);
    expect(pb5k).toBeDefined();
    expect(pb5k!.elapsedSec).toBeLessThan(1600);
    expect(pb10k).toBeUndefined();
  });

  it('ignores impossible GPS spike velocities (< 2:00/km) and short streams', () => {
    expect(detectPersonalBests([0], [0])).toEqual([]);

    // 1000m covered in 50s (GPS glitch)
    const timeSec = Array.from({ length: 51 }, (_, i) => i);
    const distM = timeSec.map((t) => t * 20);
    expect(detectPersonalBests(timeSec, distM)).toEqual([]);
  });
});
