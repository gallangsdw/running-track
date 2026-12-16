import { StreamPreviewPayload } from '../../database/schema';
import {
  RawStreams,
  SportType,
} from './providers/data-provider.interface';
import { ColumnarStreamFile } from './storage/stream-storage.interface';

const FUZZY_TIME_DIFF_MS = 60_000;
const FUZZY_DISTANCE_RATIO = 0.02;

/**
 * Mengecek kecocokan duplikat fuzzy lintas sumber (TRD §2.2):
 * selisih waktu mulai <= 60 detik DAN selisih jarak <= 2%.
 */
export function isFuzzyDuplicate(
  candidate: { startedAt: Date; distanceM: number },
  existing: { startedAt: Date; distanceM: number },
): boolean {
  const timeDiffMs = Math.abs(
    candidate.startedAt.getTime() - existing.startedAt.getTime(),
  );
  if (timeDiffMs > FUZZY_TIME_DIFF_MS) {
    return false;
  }

  const baseDist = Math.max(existing.distanceM, candidate.distanceM);
  if (baseDist <= 0) {
    return candidate.distanceM === existing.distanceM;
  }

  const distDiffRatio =
    Math.abs(candidate.distanceM - existing.distanceM) / baseDist;
  return distDiffRatio <= FUZZY_DISTANCE_RATIO;
}

const STRENGTH_SPORT_TYPES = new Set([
  'weighttraining',
  'weight_training',
  'weight training',
  'strength',
  'strength_training',
  'strength training',
  'workout',
  'crossfit',
  'core',
  'core_training',
  'core training',
  'functional_strength',
  'traditional_strength_training',
  'gym',
]);

export function mapSportType(raw?: string | null): SportType {
  const normalized = (raw ?? '').trim().toLowerCase();
  if (normalized === 'run' || normalized === 'running') {
    return 'Run';
  }
  if (normalized === 'trailrun' || normalized === 'trail_run' || normalized === 'trail running') {
    return 'TrailRun';
  }
  if (
    normalized === 'virtualrun' ||
    normalized === 'virtual_run' ||
    normalized === 'treadmill' ||
    normalized === 'indoor_running'
  ) {
    return 'VirtualRun';
  }
  if (STRENGTH_SPORT_TYPES.has(normalized)) {
    return 'Strength';
  }
  return 'Other';
}

export function isRunningSport(sportType: SportType): boolean {
  return (
    sportType === 'Run' ||
    sportType === 'TrailRun' ||
    sportType === 'VirtualRun'
  );
}

export function isStrengthSport(sportType: SportType): boolean {
  return sportType === 'Strength';
}

export function isSupportedSport(sportType: SportType): boolean {
  return isRunningSport(sportType) || isStrengthSport(sportType);
}

export function speedToPaceSecPerKm(
  speedMps: number | null | undefined,
): number | null {
  if (speedMps === null || speedMps === undefined || !Number.isFinite(speedMps)) {
    return null;
  }
  if (speedMps <= 0.2) {
    return null;
  }
  return Math.round((1000 / speedMps) * 10) / 10;
}

export function buildColumnarStream(raw: RawStreams): ColumnarStreamFile {
  const len = raw.time.length;
  const lat: Array<number | null> = new Array(len);
  const lng: Array<number | null> = new Array(len);
  const alt: Array<number | null> = new Array(len);
  const paceSec: Array<number | null> = new Array(len);
  const hr: Array<number | null> = new Array(len);
  const cadence: Array<number | null> = new Array(len);

  for (let i = 0; i < len; i += 1) {
    const coord = raw.latlng?.[i];
    lat[i] = coord && Number.isFinite(coord[0]) ? coord[0] : null;
    lng[i] = coord && Number.isFinite(coord[1]) ? coord[1] : null;

    const altVal = raw.altitude?.[i];
    alt[i] =
      altVal !== undefined && altVal !== null && Number.isFinite(altVal)
        ? Math.round(altVal * 10) / 10
        : null;

    paceSec[i] = speedToPaceSecPerKm(raw.velocity?.[i]);

    const hrVal = raw.heartrate?.[i];
    hr[i] =
      hrVal !== undefined && hrVal !== null && Number.isFinite(hrVal) && hrVal > 0
        ? Math.round(hrVal)
        : null;

    const cadVal = raw.cadence?.[i];
    cadence[i] =
      cadVal !== undefined && cadVal !== null && Number.isFinite(cadVal) && cadVal > 0
        ? Math.round(cadVal)
        : null;
  }

  return {
    v: 1,
    sampleRateHz: 1,
    time: raw.time,
    lat,
    lng,
    alt,
    paceSec,
    hr,
    cadence,
  };
}

/**
 * Downsampling seragam hingga maxPoints (450 titik) untuk preview cepat di M1.
 * Di M2 akan ditingkatkan dengan LTTB penuh di Metrics Engine.
 */
export function buildStreamPreview(
  columnar: ColumnarStreamFile,
  maxPoints = 450,
): StreamPreviewPayload {
  const total = columnar.time.length;
  if (total <= maxPoints) {
    return {
      sampleCount: total,
      timeSec: columnar.time,
      paceSec: columnar.paceSec,
      hr: columnar.hr,
      altM: columnar.alt,
      lat: columnar.lat,
      lng: columnar.lng,
    };
  }

  const timeSec: number[] = [];
  const paceSec: Array<number | null> = [];
  const hr: Array<number | null> = [];
  const altM: Array<number | null> = [];
  const lat: Array<number | null> = [];
  const lng: Array<number | null> = [];

  const step = (total - 1) / (maxPoints - 1);
  for (let i = 0; i < maxPoints; i += 1) {
    const idx = Math.min(total - 1, Math.round(i * step));
    timeSec.push(columnar.time[idx]);
    paceSec.push(columnar.paceSec[idx]);
    hr.push(columnar.hr[idx]);
    altM.push(columnar.alt[idx]);
    lat.push(columnar.lat[idx]);
    lng.push(columnar.lng[idx]);
  }

  return {
    sampleCount: timeSec.length,
    timeSec,
    paceSec,
    hr,
    altM,
    lat,
    lng,
  };
}

/**
 * Memecah rentang tanggal [oldest..newest] (YYYY-MM-DD) menjadi chunk <= chunkDays
 * agar impor riwayat 1 tahun tetap hemat memori pada container Tier 1.
 */
export function splitDateRanges(
  oldestStr: string,
  newestStr: string,
  chunkDays = 30,
): Array<{ oldest: string; newest: string }> {
  const startMs = Date.parse(`${oldestStr}T00:00:00Z`);
  const endMs = Date.parse(`${newestStr}T00:00:00Z`);
  if (!Number.isFinite(startMs) || !Number.isFinite(endMs) || startMs > endMs) {
    return [];
  }

  const dayMs = 24 * 60 * 60 * 1000;
  const ranges: Array<{ oldest: string; newest: string }> = [];
  let cursor = startMs;

  while (cursor <= endMs) {
    const chunkEnd = Math.min(endMs, cursor + (chunkDays - 1) * dayMs);
    ranges.push({
      oldest: new Date(cursor).toISOString().slice(0, 10),
      newest: new Date(chunkEnd).toISOString().slice(0, 10),
    });
    cursor = chunkEnd + dayMs;
  }

  return ranges;
}

export function haversineDistanceM(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number,
): number {
  const R = 6_371_000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}
