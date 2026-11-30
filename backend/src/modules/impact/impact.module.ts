import { Module } from '@nestjs/common';
import { ImpactService } from './impact.service';

@Module({
  providers: [ImpactService],
  exports: [ImpactService],
})
export class ImpactModule {}
