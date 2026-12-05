import type { IncomingMessage, ServerResponse } from 'node:http';
import type { NestFastifyApplication } from '@nestjs/platform-fastify';
import { createApp } from '../src/bootstrap';

let cachedAppPromise: Promise<NestFastifyApplication> | null = null;

async function getApp(): Promise<NestFastifyApplication> {
  if (!cachedAppPromise) {
    cachedAppPromise = createApp()
      .then(async (app) => {
        await app.init();
        await app.getHttpAdapter().getInstance().ready();
        return app;
      })
      .catch((error) => {
        cachedAppPromise = null;
        throw error;
      });
  }
  return cachedAppPromise;
}

export default async function handler(
  req: IncomingMessage,
  res: ServerResponse,
): Promise<void> {
  const app = await getApp();
  const fastify = app.getHttpAdapter().getInstance();
  await new Promise<void>((resolve) => {
    res.once('finish', resolve);
    res.once('close', resolve);
    fastify.server.emit('request', req, res);
  });
}
