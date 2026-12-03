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
  CreateGearDto,
  UpdateGearDto,
  createGearSchema,
  updateGearSchema,
} from './dto/gear.dto';
import { GearService } from './gear.service';

@ApiTags('gear')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('gears')
export class GearController {
  constructor(
    @Inject(GearService) private readonly gearService: GearService,
  ) {}

  @Get()
  @ApiOperation({ summary: 'Daftar sepatu & pakaian pelari' })
  @ApiQuery({ name: 'type', required: false, enum: ['shoe', 'apparel'] })
  @ApiQuery({ name: 'includeRetired', required: false, type: Boolean })
  @ApiOkResponse({ description: 'Daftar gear berhasil diambil' })
  async listGears(
    @CurrentUser() user: AuthenticatedUser,
    @Query('type') type?: 'shoe' | 'apparel',
    @Query('includeRetired') includeRetired?: string,
  ) {
    return this.gearService.listGears(user.userId, {
      type: type === 'shoe' || type === 'apparel' ? type : undefined,
      includeRetired:
        includeRetired === 'false'
          ? false
          : includeRetired === 'true'
            ? true
            : undefined,
    });
  }

  @Post()
  @ApiOperation({ summary: 'Tambah sepatu atau item pakaian baru' })
  @ApiBody({ type: CreateGearDto })
  @ApiOkResponse({ description: 'Gear berhasil dibuat' })
  async createGear(
    @CurrentUser() user: AuthenticatedUser,
    @Body() body: CreateGearDto,
  ) {
    const dto = parseWithZod(createGearSchema, body);
    return this.gearService.createGear(user.userId, dto);
  }

  @Patch(':id')
  @ApiOperation({
    summary: 'Perbarui detail gear, set default, atau arsipkan (retired)',
  })
  @ApiParam({ name: 'id', type: String })
  @ApiBody({ type: UpdateGearDto })
  @ApiOkResponse({ description: 'Gear berhasil diperbarui' })
  async updateGear(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
    @Body() body: UpdateGearDto,
  ) {
    const dto = parseWithZod(updateGearSchema, body);
    return this.gearService.updateGear(user.userId, id, dto);
  }

  @Delete(':id')
  @ApiOperation({ summary: 'Hapus gear secara permanen' })
  @ApiParam({ name: 'id', type: String })
  @ApiOkResponse({ description: 'Gear berhasil dihapus' })
  async deleteGear(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id') id: string,
  ) {
    return this.gearService.deleteGear(user.userId, id);
  }
}
