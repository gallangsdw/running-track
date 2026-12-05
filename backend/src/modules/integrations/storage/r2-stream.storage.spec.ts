import { promisify } from 'node:util';
import { gunzip } from 'node:zlib';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ColumnarStreamFile } from './stream-storage.interface';

const gunzipAsync = promisify(gunzip);

const sendMock = vi.fn();
const s3Configs: Array<Record<string, unknown>> = [];

vi.mock('@aws-sdk/client-s3', () => {
  class S3Client {
    constructor(config: Record<string, unknown>) {
      s3Configs.push(config);
    }
    send = sendMock;
  }
  class PutObjectCommand {
    constructor(public readonly input: Record<string, unknown>) {}
  }
  class GetObjectCommand {
    constructor(public readonly input: Record<string, unknown>) {}
  }
  class DeleteObjectCommand {
    constructor(public readonly input: Record<string, unknown>) {}
  }
  return {
    S3Client,
    PutObjectCommand,
    GetObjectCommand,
    DeleteObjectCommand,
  };
});

import { R2StreamStorage } from './r2-stream.storage';

describe('R2StreamStorage (Cloudflare R2 & Supabase Storage S3)', () => {
  const sample: ColumnarStreamFile = {
    v: 1,
    sampleRateHz: 1,
    time: [0, 1],
    lat: [-6.2, -6.2001],
    lng: [106.8, 106.8001],
    alt: [10, 10.5],
    paceSec: [300, 298],
    hr: [142, 145],
    cadence: [174, 176],
  };

  beforeEach(() => {
    sendMock.mockReset();
    s3Configs.length = 0;
  });

  it('defaults to region auto and forcePathStyle false for Cloudflare R2', () => {
    new R2StreamStorage({
      endpoint: 'https://account123.r2.cloudflarestorage.com',
      accessKeyId: 'r2-key',
      secretAccessKey: 'r2-secret',
      bucket: 'running-track-streams',
    });

    expect(s3Configs[0]).toMatchObject({
      region: 'auto',
      endpoint: 'https://account123.r2.cloudflarestorage.com',
      forcePathStyle: false,
      requestChecksumCalculation: 'WHEN_REQUIRED',
      responseChecksumValidation: 'WHEN_REQUIRED',
      credentials: {
        accessKeyId: 'r2-key',
        secretAccessKey: 'r2-secret',
      },
    });
  });

  it('supports Supabase Storage S3 with ap-southeast-1 and forcePathStyle true', async () => {
    const storage = new R2StreamStorage({
      endpoint: 'https://projref.storage.supabase.co/storage/v1/s3',
      accessKeyId: 'supa-key',
      secretAccessKey: 'supa-secret',
      bucket: 'running-track-streams',
      region: 'ap-southeast-1',
      forcePathStyle: true,
    });

    expect(s3Configs[0]).toMatchObject({
      region: 'ap-southeast-1',
      endpoint: 'https://projref.storage.supabase.co/storage/v1/s3',
      forcePathStyle: true,
    });

    sendMock.mockResolvedValueOnce({});
    await storage.putStream('streams/u1/a1.json.gz', sample);

    const putCmd = sendMock.mock.calls[0][0] as {
      input: { Bucket: string; Key: string; Body: Buffer; ContentType: string; ContentEncoding: string };
    };
    expect(putCmd.input.Bucket).toBe('running-track-streams');
    expect(putCmd.input.Key).toBe('streams/u1/a1.json.gz');
    expect(putCmd.input.ContentType).toBe('application/json');
    expect(putCmd.input.ContentEncoding).toBe('gzip');

    const roundTrip = JSON.parse(
      (await gunzipAsync(putCmd.input.Body)).toString('utf8'),
    ) as ColumnarStreamFile;
    expect(roundTrip).toEqual(sample);

    sendMock.mockResolvedValueOnce({
      Body: {
        transformToByteArray: async () => new Uint8Array(putCmd.input.Body),
      },
    });
    const loaded = await storage.getStream('streams/u1/a1.json.gz');
    expect(loaded).toEqual(sample);

    // Transparently decompressed JSON response (e.g., Supabase Storage S3 with ContentEncoding: gzip)
    sendMock.mockResolvedValueOnce({
      Body: {
        transformToByteArray: async () =>
          new Uint8Array(Buffer.from(JSON.stringify(sample), 'utf8')),
      },
    });
    const loadedPlain = await storage.getStream('streams/u1/a1.json.gz');
    expect(loadedPlain).toEqual(sample);

    sendMock.mockRejectedValueOnce({ $metadata: { httpStatusCode: 404 } });
    expect(await storage.getStream('streams/u1/missing.json.gz')).toBeNull();

    sendMock.mockResolvedValueOnce({});
    await storage.deleteStream('streams/u1/a1.json.gz');
    expect(sendMock).toHaveBeenCalledTimes(5);
  });
});
