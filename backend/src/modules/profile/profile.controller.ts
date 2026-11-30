import { Body, Controller, Get, Inject, Patch, UseGuards } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiBody,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { parseWithZod } from '../../common/validation/zod.util';
import { AuthenticatedUser } from '../auth/auth.service';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import {
  UpdateProfileSettingsDto,
  updateProfileSettingsSchema,
} from './dto/profile.dto';
import { ProfileService } from './profile.service';

@ApiTags('profile')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('profile')
export class ProfileController {
  constructor(
    @Inject(ProfileService)
    private readonly profileService: ProfileService,
  ) {}

  @Get('settings')
  @ApiOperation({
    summary:
      'Ambil pengaturan Zone Model, nilai threshold, tema, preferensi tile Beranda, dan batas zona aktif',
  })
  @ApiOkResponse({ description: 'Pengaturan profil berhasil diambil' })
  async getSettings(@CurrentUser() user: AuthenticatedUser) {
    return this.profileService.getSettings(user.userId);
  }

  @Patch('settings')
  @ApiOperation({
    summary:
      'Perbarui Zone Model / threshold / tema (memicu recalculation job latar belakang bila zona berubah)',
  })
  @ApiBody({ type: UpdateProfileSettingsDto })
  @ApiOkResponse({ description: 'Pengaturan profil berhasil diperbarui' })
  async updateSettings(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: UpdateProfileSettingsDto,
  ) {
    const dto = parseWithZod(updateProfileSettingsSchema, body);
    return this.profileService.updateSettings(user.userId, dto);
  }
}
