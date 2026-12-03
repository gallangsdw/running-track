import { Controller, Delete, Get, Inject, UseGuards } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { ProfileService } from './profile.service';

@ApiTags('account')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('account')
export class AccountController {
  constructor(
    @Inject(ProfileService) private readonly profileService: ProfileService,
  ) {}

  @Get('export')
  @ApiOperation({
    summary: 'Ekspor seluruh data kesehatan, aktivitas, dan rencana latihan (JSON)',
  })
  @ApiOkResponse({ description: 'Ekspor data akun berhasil' })
  async exportAccount(@CurrentUser() user: AuthenticatedUser) {
    return this.profileService.exportUserData(user.userId);
  }

  @Delete()
  @ApiOperation({
    summary: 'Hapus akun pengguna dan seluruh file stream secara permanen',
  })
  @ApiOkResponse({ description: 'Akun berhasil dihapus permanen' })
  async deleteAccount(@CurrentUser() user: AuthenticatedUser) {
    return this.profileService.deleteAccount(user.userId);
  }
}
