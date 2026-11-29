import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import * as path from 'node:path';
import { promisify } from 'node:util';
import { gunzip, gzip } from 'node:zlib';
import { ColumnarStreamFile, StreamStorage } from './stream-storage.interface';

const gzipAsync = promisify(gzip);
const gunzipAsync = promisify(gunzip);

/**
 * Adapter StreamStorage berbasis filesystem lokal terkompresi gzip
 * untuk pengembangan dan testing sebelum memakai Cloudflare R2.
 */
export class LocalStreamStorage implements StreamStorage {
  private readonly rootDir: string;

  constructor(baseDir?: string) {
    this.rootDir = path.resolve(
      baseDir ?? path.resolve(process.cwd(), '.local-streams'),
    );
  }

  async putStream(key: string, data: ColumnarStreamFile): Promise<void> {
    const filePath = this.resolveSafePath(key);
    await mkdir(path.dirname(filePath), { recursive: true });
    const compressed = await gzipAsync(Buffer.from(JSON.stringify(data), 'utf8'));
    await writeFile(filePath, compressed);
  }

  async getStream(key: string): Promise<ColumnarStreamFile | null> {
    const filePath = this.resolveSafePath(key);
    try {
      const compressed = await readFile(filePath);
      const jsonBuf = await gunzipAsync(compressed);
      return JSON.parse(jsonBuf.toString('utf8')) as ColumnarStreamFile;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
        return null;
      }
      throw error;
    }
  }

  async deleteStream(key: string): Promise<void> {
    const filePath = this.resolveSafePath(key);
    await rm(filePath, { force: true });
  }

  private resolveSafePath(key: string): string {
    const cleanKey = key.replace(/^\/+/, '');
    const target = path.resolve(this.rootDir, cleanKey);
    if (!target.startsWith(this.rootDir + path.sep) && target !== this.rootDir) {
      throw new Error(`Invalid stream storage key: ${key}`);
    }
    return target;
  }
}
