import AdmZip from 'adm-zip';
import { describe, expect, it } from 'vitest';
import { FileImportProvider } from './file-import.provider';

const SAMPLE_TCX = `<?xml version="1.0" encoding="UTF-8"?>
<TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">
  <Activities>
    <Activity Sport="Running">
      <Id>2026-11-20T05:30:00Z</Id>
      <Lap StartTime="2026-11-20T05:30:00Z">
        <TotalTimeSeconds>300</TotalTimeSeconds>
        <DistanceMeters>1000</DistanceMeters>
        <AverageHeartRateBpm><Value>146</Value></AverageHeartRateBpm>
        <Track>
          <Trackpoint>
            <Time>2026-11-20T05:30:00Z</Time>
            <Position><LatitudeDegrees>-6.2000</LatitudeDegrees><LongitudeDegrees>106.8000</LongitudeDegrees></Position>
            <AltitudeMeters>15</AltitudeMeters>
            <DistanceMeters>0</DistanceMeters>
            <HeartRateBpm><Value>142</Value></HeartRateBpm>
          </Trackpoint>
          <Trackpoint>
            <Time>2026-11-20T05:35:00Z</Time>
            <Position><LatitudeDegrees>-6.2090</LatitudeDegrees><LongitudeDegrees>106.8000</LongitudeDegrees></Position>
            <AltitudeMeters>18</AltitudeMeters>
            <DistanceMeters>1000</DistanceMeters>
            <HeartRateBpm><Value>150</Value></HeartRateBpm>
          </Trackpoint>
        </Track>
      </Lap>
    </Activity>
  </Activities>
</TrainingCenterDatabase>`;

const SAMPLE_GPX = `<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">
  <trk>
    <name>Morning Run</name>
    <type>running</type>
    <trkseg>
      <trkpt lat="-6.2000" lon="106.8000">
        <ele>10</ele>
        <time>2026-11-15T06:00:00Z</time>
        <extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>138</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions>
      </trkpt>
      <trkpt lat="-6.2045" lon="106.8000">
        <ele>12</ele>
        <time>2026-11-15T06:02:30Z</time>
        <extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>144</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions>
      </trkpt>
    </trkseg>
  </trk>
</gpx>`;

async function buildSampleFitBuffer(): Promise<Buffer> {
  const fitSdk = await import('@garmin/fitsdk');
  const { Encoder, Profile } = fitSdk;
  const encoder = new Encoder();
  const start = new Date('2026-10-10T05:45:00Z');

  const addMesg = (mesgNum: number, fields: Record<string, unknown>) => {
    encoder.onMesg(mesgNum, fields as Parameters<typeof encoder.onMesg>[1]);
  };

  addMesg(Profile.MesgNum.FILE_ID, {
    type: 'activity',
    manufacturer: 'garmin',
    product: 1,
    timeCreated: start,
  });

  addMesg(Profile.MesgNum.RECORD, {
    timestamp: start,
    positionLat: Math.round(-6.2 * (2 ** 31 / 180)),
    positionLong: Math.round(106.8 * (2 ** 31 / 180)),
    distance: 0,
    enhancedSpeed: 3.3,
    heartRate: 145,
    cadence: 86,
  });

  addMesg(Profile.MesgNum.RECORD, {
    timestamp: new Date(start.getTime() + 60_000),
    positionLat: Math.round(-6.2018 * (2 ** 31 / 180)),
    positionLong: Math.round(106.8 * (2 ** 31 / 180)),
    distance: 200,
    enhancedSpeed: 3.4,
    heartRate: 151,
    cadence: 88,
  });

  addMesg(Profile.MesgNum.LAP, {
    startTime: start,
    totalElapsedTime: 60,
    totalTimerTime: 60,
    totalDistance: 200,
    avgHeartRate: 148,
  });

  addMesg(Profile.MesgNum.SESSION, {
    sport: 'running',
    startTime: start,
    totalElapsedTime: 60,
    totalTimerTime: 60,
    totalDistance: 200,
    avgHeartRate: 148,
    maxHeartRate: 151,
  });

  addMesg(Profile.MesgNum.ACTIVITY, {
    timestamp: new Date(start.getTime() + 60_000),
    numSessions: 1,
  });

  return Buffer.from(encoder.close());
}

describe('FileImportProvider', () => {
  const provider = new FileImportProvider();

  it('parses .fit, .tcx, .gpx, and .zip archives while collecting invalid file errors', async () => {
    const fitBuffer = await buildSampleFitBuffer();

    const zip = new AdmZip();
    zip.addFile('archive/run.fit', fitBuffer);
    zip.addFile('__MACOSX/._run.fit', Buffer.from('junk'));
    zip.addFile('archive/morning.gpx', Buffer.from(SAMPLE_GPX, 'utf8'));

    const result = await provider.parseFiles([
      { filename: 'solo.tcx', buffer: Buffer.from(SAMPLE_TCX, 'utf8') },
      { filename: 'history.zip', buffer: zip.toBuffer() },
      { filename: 'notes.txt', buffer: Buffer.from('unsupported') },
    ]);

    expect(result.errors).toHaveLength(1);
    expect(result.errors[0].filename).toBe('notes.txt');
    expect(result.activities).toHaveLength(3);

    const tcxAct = result.activities.find((a) => a.distanceM === 1000);
    expect(tcxAct?.hasHeartRate).toBe(true);
    expect(tcxAct?.laps).toHaveLength(1);

    const fitAct = result.activities.find((a) => a.distanceM === 200);
    expect(fitAct?.avgHr).toBe(148);
    expect(fitAct?.streams.cadence).toEqual([172, 176]);
    expect(fitAct?.streams.latlng?.[0]?.[0]).toBeCloseTo(-6.2, 4);

    const gpxAct = result.activities.find((a) => a.elapsedSec === 150);
    expect(gpxAct?.distanceM).toBeGreaterThan(450);
    expect(gpxAct?.avgHr).toBe(141);
  });
});
