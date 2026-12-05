import 'reflect-metadata';
import multipart from '@fastify/multipart';
import { NestFactory } from '@nestjs/core';
import {
  FastifyAdapter,
  NestFastifyApplication,
} from '@nestjs/platform-fastify';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';

export async function createApp(): Promise<NestFastifyApplication> {
  const app = await NestFactory.create<NestFastifyApplication>(
    AppModule,
    new FastifyAdapter(),
  );

  await app.register(multipart, {
    limits: {
      fileSize: 50 * 1024 * 1024, // 50 MB per file (cukup untuk arsip ZIP > 1 tahun)
      files: 20,
    },
  });

  app.setGlobalPrefix('api/v1');
  app.enableCors({ origin: true, credentials: true });

  const swaggerConfig = new DocumentBuilder()
    .setTitle('Running Track API')
    .setDescription(
      'Companion pasca-lari — Build by runner for runners. Dampak, bukan sekadar data.',
    )
    .setVersion('0.1.0')
    .addBearerAuth()
    .build();

  const document = SwaggerModule.createDocument(app, swaggerConfig);
  const swaggerOptions =
    process.env.VERCEL === '1'
      ? {
          customCssUrl:
            'https://unpkg.com/swagger-ui-dist@5/swagger-ui.css',
          customJs: [
            'https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js',
            'https://unpkg.com/swagger-ui-dist@5/swagger-ui-standalone-preset.js',
          ],
        }
      : undefined;

  SwaggerModule.setup('api/docs', app, document, swaggerOptions);

  return app;
}
