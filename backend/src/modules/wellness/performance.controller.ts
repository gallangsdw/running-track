import { Controller, Get, Inject, Query, UseGuards } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOkResponse,
  ApiOperation,
  ApiQuery,
  ApiTags,
} from '@nestjs/swagger';
import { z } from 'zod';
import { parseWithZod } from '../../common/validation/zod.util';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PerformanceRange, WellnessService } from './wellness.service';

const overviewQuerySchema = z.object({
  range: z.enum(['4w', '3m', '6m', '1y']).default('3m'),
});

@ApiTags('performance')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('performance')
export class PerformanceController {
  constructor(
    @Inject(WellnessService)
    private readonly wellnessService: WellnessService,
  ) {}

  @Get('overview')
  @ApiOperation({
    summary:
      'Ambil kurva CTL/ATL/TSB, volume mingguan, distribusi zona mingguan, dan tren Efficiency Factor',
  })
  @ApiQuery({
    name: 'range',
    required: false,
    type: String,
    enum: ['4w', '3m', '6m', '1y'],
    example: '3m',
  })
  @ApiOkResponse({ description: 'Ringkasan performa berhasil diambil' })
  async getOverview(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: Record<string, unknown>,
  ) {
    const parsed = parseWithZod(overviewQuerySchema, query);
    return this.wellnessService.getPerformanceOverview(
      user.userId,
      (parsed.range ?? '3m') as PerformanceRange,
    );
  }

  @Get('pbs')
  @ApiOperation({
    summary: 'Ambil daftar rekor Personal Best (1K, 5K, 10K, HM, FM)',
  })
  @ApiOkResponse({ description: 'Daftar Personal Best berhasil diambil' })
  async getPersonalBests(@CurrentUser() user: AuthenticatedUser) {
    return this.wellnessService.getPersonalBests(user.userId);
  }
}
