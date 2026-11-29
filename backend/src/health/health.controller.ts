import { Controller, Get } from '@nestjs/common';
import { ApiOkResponse, ApiOperation, ApiTags } from '@nestjs/swagger';

export interface HealthResponse {
  status: 'ok';
  service: string;
  version: string;
  timestamp: string;
}

@ApiTags('Health')
@Controller('health')
export class HealthController {
  @Get()
  @ApiOperation({ summary: 'Cek status layanan Running Track Backend' })
  @ApiOkResponse({ description: 'Layanan berjalan normal' })
  getHealth(): HealthResponse {
    return {
      status: 'ok',
      service: 'running-track-backend',
      version: '0.1.0',
      timestamp: new Date().toISOString(),
    };
  }
}
