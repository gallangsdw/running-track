import { Logger } from '@nestjs/common';
import { createApp } from './bootstrap';

async function bootstrap(): Promise<void> {
  const app = await createApp();
  const port = Number(process.env.PORT ?? 3000);
  await app.listen(port, '0.0.0.0');
  Logger.log(
    `Running Track Backend listening on http://0.0.0.0:${port}/api/v1 (Swagger: /api/docs)`,
    'Bootstrap',
  );
}

void bootstrap();
