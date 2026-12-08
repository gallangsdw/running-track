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
  const adapter = new FastifyAdapter();
  const app = await NestFactory.create<NestFastifyApplication>(
    AppModule,
    adapter,
  );

  // Daftarkan parser bawaan lebih dulu agar app.init() tidak mendaftarkan ulang application/json,
  // lalu ganti parser application/json agar mengizinkan body kosong (mis. dari Dio DELETE/POST tanpa body).
  adapter.registerParserMiddleware(undefined, false);
  const fastify = adapter.getInstance();
  fastify.removeContentTypeParser('application/json');
  fastify.addContentTypeParser(
    'application/json',
    { parseAs: 'string' },
    (_req, body, done) => {
      const raw = typeof body === 'string' ? body.trim() : '';
      if (!raw) {
        done(null, undefined);
        return;
      }
      try {
        done(null, JSON.parse(raw));
      } catch (error) {
        const parseError = error as Error & { statusCode?: number };
        parseError.statusCode = 400;
        done(parseError, undefined);
      }
    },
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
