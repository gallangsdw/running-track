import 'reflect-metadata';
import { ApplicationConfig, NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { describe, expect, it } from 'vitest';
import { AppModule } from './app.module';
import { UpdateActivityDto } from './modules/activities/dto/activities.dto';
import { CreateGearDto, UpdateGearDto } from './modules/gear/dto/gear.dto';
import {
  CreateBlockDto,
  DailyCronDto,
  PreviewBlockDto,
  ResolveMissedSessionDto,
  StartPauseDto,
  UpdateSessionDto,
} from './modules/plan/dto/plan.dto';
import {
  HomeTilePrefsDto,
  UpdateProfileSettingsDto,
} from './modules/profile/dto/profile.dto';

describe('OpenAPI / Swagger & Nest DI metadata (esbuild / tsx safe)', () => {
  it('boots full AppModule DI graph and builds Swagger OpenAPI document with all M2 routes', async () => {
    const ctx = await NestFactory.createApplicationContext(AppModule, {
      logger: false,
    });

    const appConfig = new ApplicationConfig();
    appConfig.setGlobalPrefix('api/v1');

    // Minimal INestApplication shim around ApplicationContext for SwaggerScanner
    const appShim = Object.assign(ctx, {
      container: (ctx as unknown as { container: unknown }).container,
      config: appConfig,
      getHttpAdapter: () => ({ getType: () => 'fastify' }),
    });

    const docConfig = new DocumentBuilder()
      .setTitle('Running Track API')
      .setVersion('0.1.0')
      .addBearerAuth()
      .build();

    const document = SwaggerModule.createDocument(
      appShim as unknown as Parameters<typeof SwaggerModule.createDocument>[0],
      docConfig,
    );
    const paths = Object.keys(document.paths);

    expect(paths).toContain('/api/v1/home/summary');
    expect(paths).toContain('/api/v1/activities');
    expect(paths).toContain('/api/v1/activities/{id}');
    expect(paths).toContain('/api/v1/activities/{id}/streams');
    expect(paths).toContain('/api/v1/performance/overview');
    expect(paths).toContain('/api/v1/performance/pbs');
    expect(paths).toContain('/api/v1/profile/settings');
    expect(paths).toContain('/api/v1/plan/current');
    expect(paths).toContain('/api/v1/plan/blocks/preview');
    expect(paths).toContain('/api/v1/plan/blocks');
    expect(paths).toContain('/api/v1/plan/sessions/{id}');
    expect(paths).toContain('/api/v1/plan/sessions/{id}/resolve-missed');
    expect(paths).toContain('/api/v1/plan/revisions/{id}/undo');
    expect(paths).toContain('/api/v1/plan/pause');
    expect(paths).toContain('/api/v1/plan/pause/end');
    expect(paths).toContain('/api/v1/plan/races');
    expect(paths).toContain('/api/v1/internal/cron/daily');
    expect(paths).toContain('/api/v1/gears');
    expect(paths).toContain('/api/v1/gears/{id}');
    expect(paths).toContain('/api/v1/account/export');
    expect(paths).toContain('/api/v1/account');

    // Verify DTO schemas exist without crashing on esbuild missing design:type
    const schemas = document.components?.schemas ?? {};
    expect(schemas[UpdateActivityDto.name]).toBeDefined();
    expect(schemas[HomeTilePrefsDto.name]).toBeDefined();
    expect(schemas[UpdateProfileSettingsDto.name]).toBeDefined();
    expect(schemas[PreviewBlockDto.name]).toBeDefined();
    expect(schemas[CreateBlockDto.name]).toBeDefined();
    expect(schemas[UpdateSessionDto.name]).toBeDefined();
    expect(schemas[ResolveMissedSessionDto.name]).toBeDefined();
    expect(schemas[StartPauseDto.name]).toBeDefined();
    expect(schemas[DailyCronDto.name]).toBeDefined();
    expect(schemas[CreateGearDto.name]).toBeDefined();
    expect(schemas[UpdateGearDto.name]).toBeDefined();

    await ctx.close();
  });
});
