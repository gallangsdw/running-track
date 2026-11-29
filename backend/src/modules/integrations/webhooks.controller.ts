import {
  Body,
  Controller,
  Headers,
  HttpCode,
  HttpStatus,
  Inject,
  Post,
} from '@nestjs/common';
import { ApiBody, ApiHeader, ApiOkResponse, ApiOperation, ApiTags } from '@nestjs/swagger';
import { IntegrationsService } from './integrations.service';

@ApiTags('webhooks')
@Controller('webhooks')
export class WebhooksController {
  constructor(
    @Inject(IntegrationsService)
    private readonly integrationsService: IntegrationsService,
  ) {}

  @Post('intervals')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: 'Endpoint penerima webhook real-time dari Intervals.icu',
  })
  @ApiHeader({
    name: 'x-intervals-secret',
    required: true,
    description: 'Webhook secret dari response connect Intervals.icu',
  })
  @ApiBody({
    schema: {
      type: 'object',
      example: {
        events: [{ athlete_id: 'i123456', type: 'ACTIVITY_UPLOADED' }],
      },
    },
  })
  @ApiOkResponse({ description: 'Webhook diterima dan diverifikasi' })
  async handleIntervalsWebhook(
    @Headers() headers: Record<string, string | string[] | undefined>,
    @Body() body: unknown,
  ) {
    return this.integrationsService.handleIntervalsWebhook(headers, body);
  }
}
