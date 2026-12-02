import { Module } from '@nestjs/common';
import { ImpactModule } from '../impact/impact.module';
import { StreamStorageModule } from '../integrations/storage/stream-storage.module';
import { MetricsService } from './metrics.service';

@Module({
  imports: [StreamStorageModule, ImpactModule],
  providers: [MetricsService],
  exports: [MetricsService],
})
export class MetricsModule {}
