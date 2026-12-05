import { timingSafeEqual } from 'node:crypto';
import {
  Body,
  Controller,
  Headers,
  HttpCode,
  HttpStatus,
  Inject,
  Post,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import {
  ApiBody,
  ApiHeader,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { parseWithZod } from '../../common/validation/zod.util';
import { DailyCronDto, dailyCronSchema } from './dto/plan.dto';
import { PlanService } from './plan.service';

@ApiTags('internal')
@Controller('internal/cron')
export class InternalCronController {
  constructor(
    @Inject(PlanService) private readonly planService: PlanService,
  ) {}

  @Post('daily')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      'Cron harian Tier-1 (04:00 WIB): tandai sesi terlewat & transisi blok active -> recovery -> completed',
  })
  @ApiHeader({
    name: 'x-cron-secret',
    required: true,
    description: 'Internal API key (INTERNAL_CRON_SECRET / CRON_API_KEY)',
  })
  @ApiBody({ type: DailyCronDto, required: false })
  @ApiOkResponse({ description: 'Daily cron berhasil dijalankan' })
  async runDailyCron(
    @Headers('x-cron-secret') secret: string | undefined,
    @Body() body?: DailyCronDto,
  ) {
    const expected =
      process.env.INTERNAL_CRON_SECRET || process.env.CRON_API_KEY;
    if (!expected) {
      throw new ServiceUnavailableException(
        'INTERNAL_CRON_SECRET / CRON_API_KEY belum dikonfigurasi.',
      );
    }

    if (!secret) {
      throw new UnauthorizedException('Header x-cron-secret wajib diisi.');
    }

    const a = Buffer.from(secret, 'utf8');
    const b = Buffer.from(expected, 'utf8');
    if (a.length !== b.length || !timingSafeEqual(a, b)) {
      throw new UnauthorizedException('x-cron-secret tidak valid.');
    }

    const dto = parseWithZod(dailyCronSchema, body ?? {});
    return this.planService.runDailyCron(dto.date);
  }
}
