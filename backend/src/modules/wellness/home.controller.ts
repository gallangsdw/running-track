import { Controller, Get, Inject, UseGuards } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { WellnessService } from './wellness.service';

@ApiTags('home')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('home')
export class HomeController {
  constructor(
    @Inject(WellnessService)
    private readonly wellnessService: WellnessService,
  ) {}

  @Get('summary')
  @ApiOperation({
    summary:
      'Ambil payload ringkasan Beranda 1-shot (mode, 4 tile status, mode tile, 10 aktivitas terbaru, status sync)',
  })
  @ApiOkResponse({ description: 'Ringkasan Beranda berhasil diambil' })
  async getHomeSummary(@CurrentUser() user: AuthenticatedUser) {
    return this.wellnessService.getHomeSummary(user.userId);
  }
}
