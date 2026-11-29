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
}

/**
 * Adapter StreamStorage untuk Cloudflare R2 (S3-compatible) menyimpan file
 * columnar JSON terkompresi gzip pada key `streams/{userId}/{activityId}.json.gz`.
 */
export class R2StreamStorage implements StreamStorage {
  private readonly client: S3Client;
  private readonly bucket: string;

  constructor(config: R2StorageConfig) {
    this.bucket = config.bucket;
    this.client = new S3Client({
      region: 'auto',
      endpoint: config.endpoint,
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
      const jsonBuf = await gunzipAsync(Buffer.from(bytes));
      return JSON.parse(jsonBuf.toString('utf8')) as ColumnarStreamFile;
    } catch (error) {
      const name = (error as { name?: string }).name;
      if (name === 'NoSuchKey' || name === 'NotFound') {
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
