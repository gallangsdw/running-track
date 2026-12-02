import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { GearModule } from '../gear/gear.module';
import { MetricsModule } from '../metrics/metrics.module';
import { PlanModule } from '../plan/plan.module';
import { IngestionService } from './ingestion.service';
import { IntegrationsController } from './integrations.controller';
import { IntegrationsService } from './integrations.service';
import { FileImportProvider } from './providers/file-import.provider';
import { IntervalsProvider } from './providers/intervals.provider';
import { StreamStorageModule } from './storage/stream-storage.module';
import { WebhooksController } from './webhooks.controller';

@Module({
  imports: [AuthModule, StreamStorageModule, MetricsModule, PlanModule, GearModule],
  controllers: [IntegrationsController, WebhooksController],
  providers: [
    IntervalsProvider,
    FileImportProvider,
    IngestionService,
    IntegrationsService,
  ],
  exports: [IngestionService, IntegrationsService, StreamStorageModule],
})
export class IntegrationsModule {}
