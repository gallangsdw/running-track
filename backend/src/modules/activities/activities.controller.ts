import {
  Body,
  Controller,
  Get,
  Inject,
  Param,
  Patch,
  Query,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiBody,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiQuery,
  ApiTags,
} from '@nestjs/swagger';
import { z } from 'zod';
import { parseWithZod } from '../../common/validation/zod.util';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { ActivitiesService } from './activities.service';
import { UpdateActivityDto, updateActivitySchema } from './dto/activities.dto';

const listActivitiesQuerySchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

const streamsQuerySchema = z.object({
  resolution: z.enum(['mobile', 'full']).default('mobile'),
});

@ApiTags('activities')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('activities')
export class ActivitiesController {
  constructor(
    @Inject(ActivitiesService)
    private readonly activitiesService: ActivitiesService,
  ) {}

  @Get()
  @ApiOperation({ summary: 'Ambil daftar aktivitas lari terpaginasi milik pengguna' })
  @ApiQuery({ name: 'limit', required: false, type: Number, example: 20 })
  @ApiQuery({ name: 'offset', required: false, type: Number, example: 0 })
  @ApiOkResponse({ description: 'Daftar aktivitas lari berhasil diambil' })
  async listActivities(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: Record<string, unknown>,
  ) {
    const parsed = parseWithZod(listActivitiesQuerySchema, query);
    return this.activitiesService.listActivities(user.userId, {
      limit: parsed.limit ?? 20,
      offset: parsed.offset ?? 0,
    });
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Ambil detail aktivitas lengkap beserta metrik, lap, PB, gear, dan impact_analysis',
  })
  @ApiParam({ name: 'id', type: String, description: 'UUID aktivitas' })
  @ApiOkResponse({ description: 'Detail aktivitas berhasil diambil' })
  async getActivityDetail(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') activityId: string,
  ) {
    return this.activitiesService.getActivityDetail(user.userId, activityId);
  }

  @Get(':id/streams')
  @ApiOperation({
    summary: 'Ambil stream aktivitas (mobile: 450 titik LTTB; full: resolusi penuh 1 detik)',
  })
  @ApiParam({ name: 'id', type: String, description: 'UUID aktivitas' })
  @ApiQuery({
    name: 'resolution',
    required: false,
    type: String,
    enum: ['mobile', 'full'],
    example: 'mobile',
  })
  @ApiOkResponse({ description: 'Stream aktivitas berhasil diambil' })
  async getActivityStreams(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') activityId: string,
    @Query() query: Record<string, unknown>,
  ) {
    const parsed = parseWithZod(streamsQuerySchema, query);
    return this.activitiesService.getActivityStreams(
      user.userId,
      activityId,
      parsed.resolution ?? 'mobile',
    );
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Perbarui judul, catatan, dan gear yang dipakai pada aktivitas' })
  @ApiParam({ name: 'id', type: String, description: 'UUID aktivitas' })
  @ApiBody({ type: UpdateActivityDto })
  @ApiOkResponse({ description: 'Aktivitas berhasil diperbarui' })
  async updateActivity(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') activityId: string,
    @Body() body: UpdateActivityDto,
  ) {
    const dto = parseWithZod(updateActivitySchema, body);
    return this.activitiesService.updateActivity(user.userId, activityId, dto);
  }
}
