import { createHash } from 'node:crypto';
import * as path from 'node:path';
import { pathToFileURL } from 'node:url';
import { Injectable } from '@nestjs/common';
import AdmZip from 'adm-zip';
import { XMLParser } from 'fast-xml-parser';
import {
  haversineDistanceM,
  isSupportedSport,
  mapSportType,
} from '../ingestion.utils';
import {
  RawActivityPayload,
  RawLap,
  RawStreams,
} from './data-provider.interface';

const SEMICIRCLE_TO_DEG = 180 / 2 ** 31;

const dynamicImport = new Function(
  'moduleUrl',
  'return import(moduleUrl)',
) as (moduleUrl: string) => Promise<typeof import('@garmin/fitsdk')>;

const loadFitSdk = async (): Promise<typeof import('@garmin/fitsdk')> => {
  try {
    return await import('@garmin/fitsdk');
  } catch {
    const entryUrl = pathToFileURL(require.resolve('@garmin/fitsdk')).href;
    return dynamicImport(entryUrl);
  }
};

export interface UploadedImportFile {
  filename: string;
  buffer: Buffer;
}

export interface FileImportParseError {
  filename: string;
  reason: string;
}

export interface FileImportParseResult {
  activities: RawActivityPayload[];
  errors: FileImportParseError[];
}

@Injectable()
export class FileImportProvider {
  private readonly xmlParser = new XMLParser({
    ignoreAttributes: false,
    attributeNamePrefix: '@_',
    isArray: (tagName) =>
      ['Activity', 'Lap', 'Track', 'Trackpoint', 'trk', 'trkseg', 'trkpt'].includes(
        tagName,
      ),
  });

  async parseFiles(files: UploadedImportFile[]): Promise<FileImportParseResult> {
    const expanded: UploadedImportFile[] = [];
    const errors: FileImportParseError[] = [];

    for (const file of files) {
      const ext = path.extname(file.filename).toLowerCase();
      if (ext === '.zip') {
        try {
          const zip = new AdmZip(file.buffer);
          for (const entry of zip.getEntries()) {
            if (entry.isDirectory || entry.entryName.startsWith('__MACOSX')) {
              continue;
            }
            const innerExt = path.extname(entry.entryName).toLowerCase();
            if (['.fit', '.tcx', '.gpx'].includes(innerExt)) {
              expanded.push({
                filename: path.basename(entry.entryName),
                buffer: entry.getData(),
              });
            }
          }
        } catch (error) {
          errors.push({
            filename: file.filename,
            reason: `Arsip ZIP rusak: ${(error as Error).message}`,
          });
        }
      } else {
        expanded.push(file);
      }
    }

    const activities: RawActivityPayload[] = [];

    for (const file of expanded) {
      const ext = path.extname(file.filename).toLowerCase();
      try {
        if (ext === '.fit') {
          const parsed = await this.parseFit(file);
          if (parsed) {
            activities.push(parsed);
          } else {
            errors.push({
              filename: file.filename,
              reason: 'File FIT bukan aktivitas lari atau tidak memiliki data sesi.',
            });
          }
        } else if (ext === '.tcx') {
          const parsedList = this.parseTcx(file);
          if (parsedList.length === 0) {
            errors.push({
              filename: file.filename,
              reason: 'File TCX tidak memiliki aktivitas lari yang valid.',
            });
          } else {
            activities.push(...parsedList);
          }
        } else if (ext === '.gpx') {
          const parsed = this.parseGpx(file);
          if (parsed) {
            activities.push(parsed);
          } else {
            errors.push({
              filename: file.filename,
              reason: 'File GPX tidak memiliki trackpoint yang valid.',
            });
          }
        } else {
          errors.push({
            filename: file.filename,
            reason: `Ekstensi file ${ext || '(kosong)'} tidak didukung. Gunakan .fit, .tcx, .gpx, atau .zip.`,
          });
        }
      } catch (error) {
        errors.push({
          filename: file.filename,
          reason: (error as Error).message,
        });
      }
    }

    return { activities, errors };
  }

  private async parseFit(
    file: UploadedImportFile,
  ): Promise<RawActivityPayload | null> {
    const { Decoder, Stream } = await loadFitSdk();
    const stream = Stream.fromBuffer(file.buffer);
    if (!Decoder.isFIT(stream)) {
      throw new Error('Header file bukan format FIT yang valid.');
    }

    const decoder = new Decoder(stream);
    const { messages, errors } = decoder.read({
      convertDateTimesToDates: true,
      convertTypesToStrings: true,
    });

    if (errors.length > 0 && (!messages.recordMesgs || messages.recordMesgs.length === 0)) {
      throw new Error(errors[0].message);
    }

    const session = messages.sessionMesgs?.[0];
    const sportType = mapSportType(
      session?.sport ? String(session.sport) : 'Run',
    );
    if (!isSupportedSport(sportType)) {
      return null;
    }

    const records = messages.recordMesgs ?? [];
    if (records.length === 0 && !session) {
      return null;
    }

    const firstTimestamp =
      this.toDate(session?.startTime) ??
      this.toDate(records[0]?.timestamp) ??
      new Date();

    const startMs = firstTimestamp.getTime();
    const time: number[] = [];
    const latlng: Array<[number, number] | null> = [];
    const altitude: Array<number | null> = [];
    const velocity: Array<number | null> = [];
    const heartrate: Array<number | null> = [];
    const cadence: Array<number | null> = [];

    for (let i = 0; i < records.length; i += 1) {
      const rec = records[i];
      const recDate = this.toDate(rec.timestamp);
      const tSec = recDate
        ? Math.max(0, Math.round((recDate.getTime() - startMs) / 1000))
        : i;
      time.push(tSec);

      if (
        typeof rec.positionLat === 'number' &&
        typeof rec.positionLong === 'number'
      ) {
        latlng.push([
          rec.positionLat * SEMICIRCLE_TO_DEG,
          rec.positionLong * SEMICIRCLE_TO_DEG,
        ]);
      } else {
        latlng.push(null);
      }

      const altVal = rec.enhancedAltitude ?? rec.altitude;
      altitude.push(typeof altVal === 'number' ? altVal : null);

      const spdVal = rec.enhancedSpeed ?? rec.speed;
      velocity.push(typeof spdVal === 'number' ? spdVal : null);

      heartrate.push(
        typeof rec.heartRate === 'number' && rec.heartRate > 0
          ? rec.heartRate
          : null,
      );
      cadence.push(
        typeof rec.cadence === 'number' && rec.cadence > 0
          ? rec.cadence * 2
          : null,
      );
    }

    const laps: RawLap[] = (messages.lapMesgs ?? []).map((lap, idx) => {
      const distanceM = Number(lap.totalDistance ?? 0);
      const durationSec = Math.max(
        1,
        Math.round(Number(lap.totalTimerTime ?? lap.totalElapsedTime ?? 1)),
      );
      return {
        lapIndex: idx + 1,
        distanceM,
        durationSec,
        avgPaceSec:
          distanceM > 0
            ? Math.round(((durationSec / distanceM) * 1000) * 10) / 10
            : null,
        avgHr:
          typeof lap.avgHeartRate === 'number'
            ? Math.round(lap.avgHeartRate)
            : null,
        elevGainM:
          typeof lap.totalAscent === 'number' ? lap.totalAscent : null,
        avgCadence:
          typeof lap.avgRunningCadence === 'number'
            ? Math.round(lap.avgRunningCadence * 2)
            : typeof lap.avgCadence === 'number'
              ? Math.round(lap.avgCadence * 2)
              : null,
      };
    });

    const hrValid = heartrate.filter((v): v is number => v !== null);
    const hasHeartRate =
      hrValid.length > 0 || (Number(session?.avgHeartRate ?? 0) > 0);
    const distanceM = Number(
      session?.totalDistance ??
        records[records.length - 1]?.distance ??
        0,
    );
    const elapsedSec = Math.max(
      1,
      Math.round(
        Number(
          session?.totalElapsedTime ??
            (time.length > 0 ? time[time.length - 1] : 1),
        ),
      ),
    );
    const movingSec = Math.max(
      1,
      Math.round(Number(session?.totalTimerTime ?? elapsedSec)),
    );

    return {
      externalId: this.buildExternalId(file.buffer),
      source: 'file_import',
      startedAt: firstTimestamp,
      elapsedSec,
      movingSec,
      distanceM,
      elevationGainM:
        typeof session?.totalAscent === 'number' ? session.totalAscent : null,
      avgHr:
        typeof session?.avgHeartRate === 'number'
          ? Math.round(session.avgHeartRate)
          : hrValid.length > 0
            ? Math.round(hrValid.reduce((a, b) => a + b, 0) / hrValid.length)
            : null,
      maxHr:
        typeof session?.maxHeartRate === 'number'
          ? Math.round(session.maxHeartRate)
          : hrValid.length > 0
            ? Math.max(...hrValid)
            : null,
      avgCadence:
        typeof session?.avgRunningCadence === 'number'
          ? Math.round(session.avgRunningCadence * 2)
          : null,
      sportType,
      hasHeartRate,
      laps,
      streams: {
        time,
        latlng,
        altitude,
        velocity,
        heartrate,
        cadence,
      },
    };
  }

  private parseTcx(file: UploadedImportFile): RawActivityPayload[] {
    const parsed = this.xmlParser.parse(file.buffer.toString('utf8')) as {
      TrainingCenterDatabase?: {
        Activities?: {
          Activity?: Array<Record<string, unknown>>;
        };
      };
    };

    const rawActivities =
      parsed.TrainingCenterDatabase?.Activities?.Activity ?? [];
    const results: RawActivityPayload[] = [];

    rawActivities.forEach((act, actIdx) => {
      const sportType = mapSportType(
        typeof act['@_Sport'] === 'string' ? act['@_Sport'] : 'Run',
      );
      if (!isSupportedSport(sportType)) {
        return;
      }

      const rawLaps = (Array.isArray(act.Lap) ? act.Lap : []) as Array<
        Record<string, unknown>
      >;

      const time: number[] = [];
      const latlng: Array<[number, number] | null> = [];
      const altitude: Array<number | null> = [];
      const velocity: Array<number | null> = [];
      const heartrate: Array<number | null> = [];
      const cadence: Array<number | null> = [];
      const laps: RawLap[] = [];

      let startMs: number | null = null;
      let prevDistM = 0;
      let prevTSec = 0;
      let totalDistM = 0;
      let totalElapsedSec = 0;

      rawLaps.forEach((lap, lapIdx) => {
        const lapDist = Number(lap.DistanceMeters ?? 0);
        const lapSec = Math.max(1, Math.round(Number(lap.TotalTimeSeconds ?? 1)));
        totalDistM += lapDist;
        totalElapsedSec += lapSec;

        const lapHrObj = lap.AverageHeartRateBpm as { Value?: number } | undefined;
        laps.push({
          lapIndex: lapIdx + 1,
          distanceM: lapDist,
          durationSec: lapSec,
          avgPaceSec:
            lapDist > 0
              ? Math.round(((lapSec / lapDist) * 1000) * 10) / 10
              : null,
          avgHr: lapHrObj?.Value ? Math.round(Number(lapHrObj.Value)) : null,
          elevGainM: null,
          avgCadence:
            typeof lap.Cadence === 'number'
              ? Math.round(lap.Cadence * 2)
              : null,
        });

        const tracks = (Array.isArray(lap.Track) ? lap.Track : []) as Array<{
          Trackpoint?: Array<Record<string, unknown>>;
        }>;
        for (const track of tracks) {
          const points = track.Trackpoint ?? [];
          for (const tp of points) {
            const tpDate = this.toDate(tp.Time);
            if (!tpDate) {
              continue;
            }
            if (startMs === null) {
              startMs = tpDate.getTime();
            }

            const tSec = Math.max(
              0,
              Math.round((tpDate.getTime() - startMs) / 1000),
            );
            time.push(tSec);

            const pos = tp.Position as
              | { LatitudeDegrees?: number; LongitudeDegrees?: number }
              | undefined;
            if (
              typeof pos?.LatitudeDegrees === 'number' &&
              typeof pos?.LongitudeDegrees === 'number'
            ) {
              latlng.push([pos.LatitudeDegrees, pos.LongitudeDegrees]);
            } else {
              latlng.push(null);
            }

            altitude.push(
              typeof tp.AltitudeMeters === 'number' ? tp.AltitudeMeters : null,
            );

            const distM =
              typeof tp.DistanceMeters === 'number'
                ? tp.DistanceMeters
                : prevDistM;
            const dt = tSec - prevTSec;
            const spd =
              dt > 0 && distM >= prevDistM ? (distM - prevDistM) / dt : null;
            velocity.push(spd);
            prevDistM = distM;
            prevTSec = tSec;

            const hrObj = tp.HeartRateBpm as { Value?: number } | undefined;
            heartrate.push(
              hrObj?.Value && Number(hrObj.Value) > 0
                ? Math.round(Number(hrObj.Value))
                : null,
            );

            const ext = tp.Extensions as
              | { TPX?: { RunCadence?: number } }
              | undefined;
            const runCad = ext?.TPX?.RunCadence ?? (tp.Cadence as number | undefined);
            cadence.push(
              typeof runCad === 'number' && runCad > 0
                ? Math.round(runCad * 2)
                : null,
            );
          }
        }
      });

      const startedAt =
        startMs !== null
          ? new Date(startMs)
          : this.toDate(act.Id) ?? new Date();
      const hrValid = heartrate.filter((v): v is number => v !== null);
      const finalDistM = totalDistM > 0 ? totalDistM : prevDistM;
      const finalElapsed =
        totalElapsedSec > 0
          ? totalElapsedSec
          : time.length > 0
            ? Math.max(1, time[time.length - 1])
            : 1;

      results.push({
        externalId: `${this.buildExternalId(file.buffer)}:${actIdx}`,
        source: 'file_import',
        startedAt,
        elapsedSec: finalElapsed,
        movingSec: finalElapsed,
        distanceM: finalDistM,
        elevationGainM: this.computeElevGain(altitude),
        avgHr:
          hrValid.length > 0
            ? Math.round(hrValid.reduce((a, b) => a + b, 0) / hrValid.length)
            : null,
        maxHr: hrValid.length > 0 ? Math.max(...hrValid) : null,
        avgCadence: null,
        sportType,
        hasHeartRate: hrValid.length > 0,
        laps,
        streams: {
          time,
          latlng,
          altitude,
          velocity,
          heartrate,
          cadence,
        },
      });
    });

    return results;
  }

  private parseGpx(file: UploadedImportFile): RawActivityPayload | null {
    const parsed = this.xmlParser.parse(file.buffer.toString('utf8')) as {
      gpx?: {
        trk?: Array<{
          type?: string;
          trkseg?: Array<{
            trkpt?: Array<Record<string, unknown>>;
          }>;
        }>;
      };
    };

    const tracks = parsed.gpx?.trk ?? [];
    if (tracks.length === 0) {
      return null;
    }

    const sportType = mapSportType(tracks[0]?.type ?? 'Run');
    if (!isSupportedSport(sportType)) {
      return null;
    }

    const time: number[] = [];
    const latlng: Array<[number, number] | null> = [];
    const altitude: Array<number | null> = [];
    const velocity: Array<number | null> = [];
    const heartrate: Array<number | null> = [];
    const cadence: Array<number | null> = [];

    let startMs: number | null = null;
    let totalDistanceM = 0;
    let prevCoord: [number, number] | null = null;
    let prevTSec = 0;

    for (const trk of tracks) {
      for (const seg of trk.trkseg ?? []) {
        for (const pt of seg.trkpt ?? []) {
          const lat = Number(pt['@_lat']);
          const lon = Number(pt['@_lon']);
          if (!Number.isFinite(lat) || !Number.isFinite(lon)) {
            continue;
          }

          const ptDate = this.toDate(pt.time);
          if (startMs === null) {
            startMs = ptDate ? ptDate.getTime() : Date.now();
          }

          const tSec = ptDate
            ? Math.max(0, Math.round((ptDate.getTime() - startMs) / 1000))
            : time.length;

          time.push(tSec);
          latlng.push([lat, lon]);
          altitude.push(typeof pt.ele === 'number' ? pt.ele : null);

          let stepDist = 0;
          if (prevCoord) {
            stepDist = haversineDistanceM(prevCoord[0], prevCoord[1], lat, lon);
            totalDistanceM += stepDist;
          }
          const dt = tSec - prevTSec;
          velocity.push(dt > 0 ? stepDist / dt : null);
          prevCoord = [lat, lon];
          prevTSec = tSec;

          const ext = pt.extensions as Record<string, unknown> | undefined;
          const tpe = (ext?.['gpxtpx:TrackPointExtension'] ??
            ext?.TrackPointExtension) as Record<string, unknown> | undefined;
          const hrVal = Number(tpe?.['gpxtpx:hr'] ?? tpe?.hr ?? ext?.hr ?? 0);
          heartrate.push(Number.isFinite(hrVal) && hrVal > 0 ? Math.round(hrVal) : null);

          const cadVal = Number(tpe?.['gpxtpx:cad'] ?? tpe?.cad ?? ext?.cad ?? 0);
          cadence.push(
            Number.isFinite(cadVal) && cadVal > 0 ? Math.round(cadVal * 2) : null,
          );
        }
      }
    }

    if (time.length === 0) {
      return null;
    }

    const elapsedSec = Math.max(1, time[time.length - 1]);
    const hrValid = heartrate.filter((v): v is number => v !== null);

    return {
      externalId: this.buildExternalId(file.buffer),
      source: 'file_import',
      startedAt: new Date(startMs ?? Date.now()),
      elapsedSec,
      movingSec: elapsedSec,
      distanceM: Math.round(totalDistanceM * 10) / 10,
      elevationGainM: this.computeElevGain(altitude),
      avgHr:
        hrValid.length > 0
          ? Math.round(hrValid.reduce((a, b) => a + b, 0) / hrValid.length)
          : null,
      maxHr: hrValid.length > 0 ? Math.max(...hrValid) : null,
      avgCadence: null,
      sportType,
      hasHeartRate: hrValid.length > 0,
      laps: [],
      streams: {
        time,
        latlng,
        altitude,
        velocity,
        heartrate,
        cadence,
      },
    };
  }

  private buildExternalId(buffer: Buffer): string {
    const hash = createHash('sha256').update(buffer).digest('hex');
    return `sha256:${hash.slice(0, 24)}`;
  }

  private toDate(value: unknown): Date | null {
    if (value instanceof Date && !Number.isNaN(value.getTime())) {
      return value;
    }
    if (typeof value === 'string' || typeof value === 'number') {
      const parsed = new Date(value);
      return Number.isNaN(parsed.getTime()) ? null : parsed;
    }
    return null;
  }

  private computeElevGain(altitude: Array<number | null>): number | null {
    let gain = 0;
    let prev: number | null = null;
    let hasData = false;
    for (const val of altitude) {
      if (val === null) {
        continue;
      }
      hasData = true;
      if (prev !== null && val > prev) {
        gain += val - prev;
      }
      prev = val;
    }
    return hasData ? Math.round(gain * 10) / 10 : null;
  }
}
