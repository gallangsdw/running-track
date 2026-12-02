import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { DatabaseModule } from './database/database.module';
import { HealthController } from './health/health.controller';
import { ActivitiesModule } from './modules/activities/activities.module';
import { AuthModule } from './modules/auth/auth.module';
import { GearModule } from './modules/gear/gear.module';
import { ImpactModule } from './modules/impact/impact.module';
import { IntegrationsModule } from './modules/integrations/integrations.module';
import { MetricsModule } from './modules/metrics/metrics.module';
import { PlanModule } from './modules/plan/plan.module';
import { ProfileModule } from './modules/profile/profile.module';
import { WellnessModule } from './modules/wellness/wellness.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      envFilePath: ['.env.local', '.env'],
    }),
    DatabaseModule,
    AuthModule,
    IntegrationsModule,
    MetricsModule,
    ImpactModule,
    PlanModule,
    ActivitiesModule,
    WellnessModule,
    ProfileModule,
    GearModule,
  ],
  controllers: [HealthController],
})
export class AppModule {}
