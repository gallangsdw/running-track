import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const { waitUntilMock } = vi.hoisted(() => ({
  waitUntilMock: vi.fn(),
}));

vi.mock('@vercel/functions', () => ({
  waitUntil: waitUntilMock,
}));

import { runInBackground } from './background.util';

describe('runInBackground', () => {
  const prevVercel = process.env.VERCEL;

  beforeEach(() => {
    waitUntilMock.mockReset();
  });

  afterEach(() => {
    if (prevVercel === undefined) {
      delete process.env.VERCEL;
    } else {
      process.env.VERCEL = prevVercel;
    }
  });

  it('does not call waitUntil outside Vercel and swallows rejected promises safely', async () => {
    delete process.env.VERCEL;
    const rejected = Promise.reject(new Error('bg error'));
    runInBackground(rejected);
    await new Promise((r) => setTimeout(r, 10));
    expect(waitUntilMock).not.toHaveBeenCalled();
  });

  it('registers promise with waitUntil when VERCEL=1', async () => {
    process.env.VERCEL = '1';
    runInBackground(Promise.resolve('done'));
    expect(waitUntilMock).toHaveBeenCalledTimes(1);
    await (waitUntilMock.mock.calls[0][0] as Promise<unknown>);
  });
});
