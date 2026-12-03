import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { GearModule } from '../gear/gear.module';
import { MetricsModule } from '../metrics/metrics.module';
import { HomeController } from './home.controller';
import { PerformanceController } from './performance.controller';
import { WellnessService } from './wellness.service';

@Module({
  imports: [AuthModule, MetricsModule, GearModule],
  controllers: [HomeController, PerformanceController],
  providers: [WellnessService],
  exports: [WellnessService],
})
export class WellnessModule {}
