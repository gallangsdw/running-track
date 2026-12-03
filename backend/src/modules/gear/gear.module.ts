import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { GearController } from './gear.controller';
import { GearService } from './gear.service';

@Module({
  imports: [AuthModule],
  controllers: [GearController],
  providers: [GearService],
  exports: [GearService],
})
export class GearModule {}
