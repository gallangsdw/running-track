import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { StreamStorageModule } from '../integrations/storage/stream-storage.module';
import { MetricsModule } from '../metrics/metrics.module';
import { ActivitiesController } from './activities.controller';
import { ActivitiesService } from './activities.service';

@Module({
  imports: [AuthModule, StreamStorageModule, MetricsModule],
  controllers: [ActivitiesController],
  providers: [ActivitiesService],
  exports: [ActivitiesService],
})
export class ActivitiesModule {}
