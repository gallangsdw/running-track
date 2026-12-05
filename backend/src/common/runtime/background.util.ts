import { waitUntil } from '@vercel/functions';

/**
 * Menjalankan promise latar belakang dengan `waitUntil` saat berada di Vercel
 * Serverless agar proses tidak dibekukan setelah response HTTP dikirim.
 */
export function runInBackground(promise: Promise<unknown>): void {
  const safePromise = promise.catch(() => undefined);
  if (process.env.VERCEL === '1') {
    waitUntil(safePromise);
    return;
  }
  void safePromise;
}
