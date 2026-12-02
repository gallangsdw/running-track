import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { GearModule } from '../gear/gear.module';
import { MetricsModule } from '../metrics/metrics.module';
import { InternalCronController } from './internal-cron.controller';
import { PlanController } from './plan.controller';
import { PlanService } from './plan.service';

@Module({
  imports: [AuthModule, MetricsModule, GearModule],
  controllers: [PlanController, InternalCronController],
  providers: [PlanService],
  exports: [PlanService],
})
export class PlanModule {}
