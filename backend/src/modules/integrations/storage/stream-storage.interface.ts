export const STREAM_STORAGE = Symbol('STREAM_STORAGE');

export interface ColumnarStreamFile {
  v: 1;
  sampleRateHz: 1;
  time: number[];
  lat: Array<number | null>;
  lng: Array<number | null>;
  alt: Array<number | null>;
  paceSec: Array<number | null>;
  hr: Array<number | null>;
  cadence: Array<number | null>;
}

export interface StreamStorage {
  putStream(key: string, data: ColumnarStreamFile): Promise<void>;
  getStream(key: string): Promise<ColumnarStreamFile | null>;
  deleteStream(key: string): Promise<void>;
}
