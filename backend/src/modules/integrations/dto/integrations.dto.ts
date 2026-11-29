import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

export const connectIntervalsSchema = z.object({
  athleteId: z.string().trim().min(1, 'Athlete ID Intervals.icu wajib diisi'),
  apiKey: z.string().trim().min(1, 'Personal API Key Intervals.icu wajib diisi'),
  importHistoryDays: z.number().int().min(1).max(365).optional(),
});

export const triggerSyncSchema = z.object({
  daysBack: z.number().int().min(1).max(365).optional(),
});

export class ConnectIntervalsDto {
  @ApiProperty({
    type: String,
    example: 'i123456',
    description: 'Athlete ID dari halaman Settings di Intervals.icu (mis. i123456)',
  })
  athleteId!: string;

  @ApiProperty({
    type: String,
    example: 'your-intervals-personal-api-key',
    description: 'Personal API Key dari Settings -> Developer Settings di Intervals.icu',
  })
  apiKey!: string;

  @ApiPropertyOptional({
    type: Number,
    example: 365,
    description: 'Rentang hari impor riwayat awal (maksimal 365 hari untuk Huawei API)',
    default: 365,
  })
  importHistoryDays?: number;
}

export class TriggerSyncDto {
  @ApiPropertyOptional({
    type: Number,
    example: 14,
    description: 'Jumlah hari ke belakang untuk delta sync',
    default: 14,
  })
  daysBack?: number;
}
