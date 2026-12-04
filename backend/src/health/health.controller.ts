import { Controller, Get } from '@nestjs/common';
import { ApiOkResponse, ApiOperation, ApiTags } from '@nestjs/swagger';

export interface HealthResponse {
  status: 'ok';
  service: string;
  version: string;
  uptimeSec: number;
  streamStorage: 'r2' | 'local';
  timestamp: string;
}

@ApiTags('Health')
@Controller('health')
export class HealthController {
  @Get()
  @ApiOperation({ summary: 'Cek status layanan Running Track Backend' })
  @ApiOkResponse({ description: 'Layanan berjalan normal' })
  getHealth(): HealthResponse {
    const hasR2 = Boolean(
      process.env.R2_ENDPOINT?.trim() &&
        process.env.R2_ACCESS_KEY_ID?.trim() &&
        process.env.R2_SECRET_ACCESS_KEY?.trim(),
    );

    return {
      status: 'ok',
      service: 'running-track-backend',
      version: '0.1.0',
      uptimeSec: Math.round(process.uptime()),
      streamStorage: hasR2 ? 'r2' : 'local',
      timestamp: new Date().toISOString(),
    };
  }
}
