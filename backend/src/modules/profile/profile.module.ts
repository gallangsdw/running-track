import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { StreamStorageModule } from '../integrations/storage/stream-storage.module';
import { MetricsModule } from '../metrics/metrics.module';
import { AccountController } from './account.controller';
import { ProfileController } from './profile.controller';
import { ProfileService } from './profile.service';

@Module({
  imports: [AuthModule, MetricsModule, StreamStorageModule],
  controllers: [ProfileController, AccountController],
  providers: [ProfileService],
  exports: [ProfileService],
})
export class ProfileModule {}
