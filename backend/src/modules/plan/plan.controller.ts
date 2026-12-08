import {
  Body,
  Controller,
  Delete,
  Get,
  Inject,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiBody,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiQuery,
  ApiTags,
} from '@nestjs/swagger';
import { parseWithZod } from '../../common/validation/zod.util';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  CreateBlockDto,
  PreviewBlockDto,
  ResolveMissedSessionDto,
  StartPauseDto,
  UpdateSessionDto,
  createBlockSchema,
  currentPlanQuerySchema,
  previewBlockSchema,
  resolveMissedSessionSchema,
  startPauseSchema,
  updateSessionSchema,
} from './dto/plan.dto';
import { PlanService } from './plan.service';

@ApiTags('plan')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('plan')
export class PlanController {
  constructor(
    @Inject(PlanService) private readonly planService: PlanService,
  ) {}

  @Get('current')
  @ApiOperation({
    summary:
      'Ambil mode aplikasi aktif, block latihan aktif, sesi terencana, dan prompt hari kosong',
  })
  @ApiQuery({ name: 'from', required: false, type: String })
  @ApiQuery({ name: 'to', required: false, type: String })
  @ApiOkResponse({ description: 'Rencana latihan aktif berhasil diambil' })
  async getCurrentPlan(
    @CurrentUser() user: AuthenticatedUser,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    const query = parseWithZod(currentPlanQuerySchema, {
      from: from || undefined,
      to: to || undefined,
    });
    return this.planService.getCurrentPlan(user.userId, query);
  }

  @Delete('current')
  @ApiOperation({
    summary:
      'Batalkan Training Block aktif/recovery secara soft-cancel dan kembali ke Mode Free',
  })
  @ApiOkResponse({
    description: 'Training Block berhasil dibatalkan dan mode kembali ke Free',
  })
  @ApiNotFoundResponse({
    description: 'Tidak ada training block aktif atau recovery untuk dibatalkan',
  })
  async cancelCurrentPlan(@CurrentUser() user: AuthenticatedUser) {
    return this.planService.cancelCurrentPlan(user.userId);
  }

  @Post('blocks/preview')
  @ApiOperation({
    summary:
      'Preview generator Training Block (6 metodologi + Safety Guard Norwegian + fase)',
  })
  @ApiBody({ type: PreviewBlockDto })
  @ApiOkResponse({ description: 'Preview Training Block berhasil dibuat' })
  async previewBlock(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: PreviewBlockDto,
  ) {
    const dto = parseWithZod(previewBlockSchema, body);
    return this.planService.previewBlock(user.userId, dto);
  }

  @Post('blocks')
  @ApiOperation({
    summary: 'Simpan Training Block baru dan aktifkan mode Training',
  })
  @ApiBody({ type: CreateBlockDto })
  @ApiOkResponse({ description: 'Training Block berhasil dibuat' })
  async createBlock(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: CreateBlockDto,
  ) {
    const dto = parseWithZod(createBlockSchema, body);
    return this.planService.createBlock(user.userId, dto);
  }

  @Get('sessions/:id')
  @ApiOperation({
    summary:
      'Detail sesi latihan (target pace/HR, segmen, aktivitas tertaut, saran pakaian)',
  })
  @ApiParam({ name: 'id', type: String })
  @ApiOkResponse({ description: 'Detail sesi berhasil diambil' })
  async getSessionDetail(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
  ) {
    return this.planService.getSessionDetail(user.userId, id);
  }

  @Patch('sessions/:id')
  @ApiOperation({ summary: 'Perbarui catatan atau status sesi latihan' })
  @ApiParam({ name: 'id', type: String })
  @ApiBody({ type: UpdateSessionDto })
  @ApiOkResponse({ description: 'Sesi berhasil diperbarui' })
  async updateSession(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
    @Body() body: UpdateSessionDto,
  ) {
    const dto = parseWithZod(updateSessionSchema, body);
    return this.planService.updateSession(user.userId, id, dto);
  }

  @Post('sessions/:id/resolve-missed')
  @ApiOperation({
    summary:
      'Selesaikan prompt hari kosong: skip, shift (Auto-Shift + snapshot Undo), atau ignore',
  })
  @ApiParam({ name: 'id', type: String })
  @ApiBody({ type: ResolveMissedSessionDto })
  @ApiOkResponse({ description: 'Sesi terlewat berhasil diproses' })
  async resolveMissedSession(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
    @Body() body: ResolveMissedSessionDto,
  ) {
    const dto = parseWithZod(resolveMissedSessionSchema, body);
    return this.planService.resolveMissedSession(user.userId, id, dto.action);
  }

  @Post('revisions/:id/undo')
  @ApiOperation({
    summary: 'Batalkan (Undo 1 klik) hasil Auto-Shift secara atomik',
  })
  @ApiParam({ name: 'id', type: String })
  @ApiOkResponse({ description: 'Jadwal berhasil dikembalikan ke snapshot' })
  async undoRevision(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
  ) {
    return this.planService.undoRevision(user.userId, id);
  }

  @Post('pause')
  @ApiOperation({
    summary: 'Aktifkan Mode Jeda (cedera / sakit / sibuk) tanpa penalti missed',
  })
  @ApiBody({ type: StartPauseDto })
  @ApiOkResponse({ description: 'Mode Jeda diaktifkan' })
  async startPause(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: StartPauseDto,
  ) {
    const dto = parseWithZod(startPauseSchema, body);
    return this.planService.startPause(user.userId, dto);
  }

  @Post('pause/end')
  @ApiOperation({ summary: 'Akhiri Mode Jeda dan kembali ke Training / Free' })
  @ApiOkResponse({ description: 'Mode Jeda diakhiri' })
  async endPause(@CurrentUser() user: AuthenticatedUser) {
    return this.planService.endPause(user.userId);
  }

  @Get('races')
  @ApiOperation({ summary: 'Riwayat race dan blok latihan pengguna' })
  @ApiOkResponse({ description: 'Daftar race berhasil diambil' })
  async listRaces(@CurrentUser() user: AuthenticatedUser) {
    return this.planService.listRaces(user.userId);
  }
}
