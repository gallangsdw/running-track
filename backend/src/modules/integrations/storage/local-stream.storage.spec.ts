import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import * as path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { LocalStreamStorage } from './local-stream.storage';
import { ColumnarStreamFile } from './stream-storage.interface';

describe('LocalStreamStorage', () => {
  const tempDirs: string[] = [];

  afterEach(async () => {
    for (const dir of tempDirs.splice(0)) {
      await rm(dir, { recursive: true, force: true });
    }
  });

  it('compresses, stores, retrieves, and deletes columnar streams', async () => {
    const dir = await mkdtemp(path.join(tmpdir(), 'rt-streams-'));
    tempDirs.push(dir);
    const storage = new LocalStreamStorage(dir);

    const payload: ColumnarStreamFile = {
      v: 1,
      sampleRateHz: 1,
      time: [0, 1, 2],
      lat: [-6.2, -6.2001, -6.2002],
      lng: [106.8, 106.8001, 106.8002],
      alt: [12.1, 12.2, 12.3],
      paceSec: [350, 348, 345],
      hr: [142, 144, 145],
      cadence: [174, 176, 176],
    };

    const key = 'streams/user-1/act-1.json.gz';
    await storage.putStream(key, payload);

    const loaded = await storage.getStream(key);
    expect(loaded).toEqual(payload);

    await storage.deleteStream(key);
    await expect(storage.getStream(key)).resolves.toBeNull();
  });

  it('rejects path traversal keys', async () => {
    const dir = await mkdtemp(path.join(tmpdir(), 'rt-streams-'));
    tempDirs.push(dir);
    const storage = new LocalStreamStorage(dir);

    await expect(storage.getStream('../../etc/passwd')).rejects.toThrow(
      'Invalid stream storage key',
    );
  });
});
