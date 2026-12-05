import { promisify } from 'node:util';
import { gunzip, gzip } from 'node:zlib';
import {
  DeleteObjectCommand,
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { ColumnarStreamFile, StreamStorage } from './stream-storage.interface';

const gzipAsync = promisify(gzip);
const gunzipAsync = promisify(gunzip);

export interface R2StorageConfig {
  endpoint: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
  region?: string;
  forcePathStyle?: boolean;
}

/**
 * Adapter StreamStorage untuk object storage S3-compatible (Cloudflare R2 maupun
 * Supabase Storage S3) menyimpan file columnar JSON terkompresi gzip pada key
 * `streams/{userId}/{activityId}.json.gz`.
 */
export class R2StreamStorage implements StreamStorage {
  private readonly client: S3Client;
  private readonly bucket: string;

  constructor(config: R2StorageConfig) {
    this.bucket = config.bucket;
    this.client = new S3Client({
      region: config.region?.trim() || 'auto',
      endpoint: config.endpoint,
      forcePathStyle: config.forcePathStyle ?? false,
      requestChecksumCalculation: 'WHEN_REQUIRED',
      responseChecksumValidation: 'WHEN_REQUIRED',
      credentials: {
        accessKeyId: config.accessKeyId,
        secretAccessKey: config.secretAccessKey,
      },
    });
  }

  async putStream(key: string, data: ColumnarStreamFile): Promise<void> {
    const compressed = await gzipAsync(Buffer.from(JSON.stringify(data), 'utf8'));
    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucket,
        Key: key,
        Body: compressed,
        ContentType: 'application/json',
        ContentEncoding: 'gzip',
      }),
    );
  }

  async getStream(key: string): Promise<ColumnarStreamFile | null> {
    try {
      const response = await this.client.send(
        new GetObjectCommand({
          Bucket: this.bucket,
          Key: key,
        }),
      );
      if (!response.Body) {
        return null;
      }
      const bytes = await response.Body.transformToByteArray();
      const buf = Buffer.from(bytes);
      const isGzipped = buf.length >= 2 && buf[0] === 0x1f && buf[1] === 0x8b;
      const jsonBuf = isGzipped ? await gunzipAsync(buf) : buf;
      return JSON.parse(jsonBuf.toString('utf8')) as ColumnarStreamFile;
    } catch (error) {
      const s3Error = error as {
        name?: string;
        $metadata?: { httpStatusCode?: number };
      };
      if (
        s3Error.name === 'NoSuchKey' ||
        s3Error.name === 'NotFound' ||
        s3Error.$metadata?.httpStatusCode === 404
      ) {
        return null;
      }
      throw error;
    }
  }

  async deleteStream(key: string): Promise<void> {
    await this.client.send(
      new DeleteObjectCommand({
        Bucket: this.bucket,
        Key: key,
      }),
    );
  }
}
