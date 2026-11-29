import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AuthModule } from '../auth/auth.module';
import { IngestionService } from './ingestion.service';
import { IntegrationsController } from './integrations.controller';
import { IntegrationsService } from './integrations.service';
import { FileImportProvider } from './providers/file-import.provider';
import { IntervalsProvider } from './providers/intervals.provider';
import { LocalStreamStorage } from './storage/local-stream.storage';
import { R2StreamStorage } from './storage/r2-stream.storage';
import { STREAM_STORAGE } from './storage/stream-storage.interface';
import { WebhooksController } from './webhooks.controller';

@Module({
  imports: [AuthModule],
  controllers: [IntegrationsController, WebhooksController],
  providers: [
    IntervalsProvider,
    FileImportProvider,
    IngestionService,
    IntegrationsService,
    {
      provide: STREAM_STORAGE,
      inject: [ConfigService],
      useFactory: (configService: ConfigService) => {
        const endpoint = configService.get<string>('R2_ENDPOINT')?.trim();
        const accessKeyId = configService.get<string>('R2_ACCESS_KEY_ID')?.trim();
        const secretAccessKey = configService
          .get<string>('R2_SECRET_ACCESS_KEY')
          ?.trim();
        const bucket =
          configService.get<string>('R2_BUCKET')?.trim() ||
          'running-track-streams';

        if (endpoint && accessKeyId && secretAccessKey) {
          return new R2StreamStorage({
            endpoint,
            accessKeyId,
            secretAccessKey,
            bucket,
          });
        }
        return new LocalStreamStorage();
      },
    },
  ],
  exports: [IngestionService, IntegrationsService, STREAM_STORAGE],
})
export class IntegrationsModule {}
