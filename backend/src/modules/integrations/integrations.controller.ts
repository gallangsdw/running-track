import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Inject,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiTags,
} from '@nestjs/swagger';
import type { FastifyRequest } from 'fastify';
import { parseWithZod } from '../../common/validation/zod.util';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  ConnectIntervalsDto,
  TriggerSyncDto,
  connectIntervalsSchema,
  triggerSyncSchema,
} from './dto/integrations.dto';
import { IntegrationsService } from './integrations.service';
import { UploadedImportFile } from './providers/file-import.provider';

@ApiTags('integrations')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class IntegrationsController {
  constructor(
    @Inject(IntegrationsService)
    private readonly integrationsService: IntegrationsService,
  ) {}

  @Post('integrations/intervals/connect')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: 'Validasi & hubungkan akun Intervals.icu (memicu impor riwayat non-blocking)',
  })
  @ApiBody({ type: ConnectIntervalsDto })
  @ApiOkResponse({ description: 'Intervals.icu berhasil ditautkan dan job impor dimulai' })
  async connectIntervals(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: ConnectIntervalsDto,
  ) {
    const dto = parseWithZod(connectIntervalsSchema, body);
    return this.integrationsService.connectIntervals(user.userId, dto);
  }

  @Delete('integrations/intervals')
  @ApiOperation({ summary: 'Putuskan koneksi akun Intervals.icu' })
  @ApiOkResponse({ description: 'Koneksi Intervals.icu dihapus' })
  async disconnectIntervals(@CurrentUser() user: AuthenticatedUser) {
    return this.integrationsService.disconnectIntervals(user.userId);
  }

  @Get('integrations/status')
  @ApiOperation({ summary: 'Cek status koneksi Intervals.icu & progres sync job terakhir' })
  @ApiOkResponse({ description: 'Status integrasi pengguna' })
  async getStatus(@CurrentUser() user: AuthenticatedUser) {
    return this.integrationsService.getStatus(user.userId);
  }

  @Post('sync/trigger')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Picu delta sync aktivitas & wellness dari Intervals.icu' })
  @ApiBody({ type: TriggerSyncDto, required: false })
  @ApiOkResponse({ description: 'Hasil delta sync' })
  async triggerSync(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body?: TriggerSyncDto,
  ) {
    const dto = parseWithZod(triggerSyncSchema, body ?? {});
    return this.integrationsService.triggerDeltaSync(user.userId, dto.daysBack);
  }

  @Get('sync/jobs/:id')
  @ApiOperation({ summary: 'Cek progres background sync job berdasarkan ID' })
  @ApiParam({
    name: 'id',
    type: String,
    description: 'UUID sync job dari initial_import atau file_import',
  })
  @ApiOkResponse({ description: 'Detail status sync job' })
  async getSyncJob(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') jobId: string,
  ) {
    return this.integrationsService.getSyncJob(user.userId, jobId);
  }

  @Post('imports/activities')
  @HttpCode(HttpStatus.OK)
  @ApiConsumes('multipart/form-data')
  @ApiOperation({
    summary: 'Impor file aktivitas manual (.fit, .tcx, .gpx, atau .zip arsip > 1 tahun)',
  })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        files: {
          type: 'array',
          items: { type: 'string', format: 'binary' },
        },
      },
    },
  })
  @ApiOkResponse({ description: 'Ringkasan impor & deduplikasi file' })
  async importActivities(
    @CurrentUser() user: AuthenticatedUser,
    @Req() request: FastifyRequest,
  ) {
    const multipartReq = request as FastifyRequest & {
      isMultipart?: () => boolean;
      parts?: () => AsyncIterableIterator<{
        type: string;
        filename?: string;
        toBuffer: () => Promise<Buffer>;
      }>;
    };

    if (!multipartReq.isMultipart || !multipartReq.isMultipart() || !multipartReq.parts) {
      throw new BadRequestException('Request harus berupa multipart/form-data.');
    }

    const uploadedFiles: UploadedImportFile[] = [];
    for await (const part of multipartReq.parts()) {
      if (part.type === 'file' && part.filename) {
        uploadedFiles.push({
          filename: part.filename,
          buffer: await part.toBuffer(),
        });
      }
    }

    return this.integrationsService.importFiles(user.userId, uploadedFiles);
  }
}
