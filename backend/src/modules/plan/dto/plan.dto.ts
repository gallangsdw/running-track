import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

const DATE_REGEX = /^\d{4}-\d{2}-\d{2}$/;

export const currentPlanQuerySchema = z.object({
  from: z.string().regex(DATE_REGEX, 'Format tanggal from harus YYYY-MM-DD').optional(),
  to: z.string().regex(DATE_REGEX, 'Format tanggal to harus YYYY-MM-DD').optional(),
});

export const previewBlockSchema = z.object({
  eventName: z.string().trim().min(1).max(120),
  eventDistanceM: z.number().int().min(1000).max(200_000),
  eventDate: z.string().regex(DATE_REGEX, 'Format tanggal harus YYYY-MM-DD'),
  startDate: z.string().regex(DATE_REGEX).optional(),
  targetTimeSec: z.number().int().positive().nullable().optional(),
  methodology: z
    .enum([
      'threshold',
      'polarized',
      'pyramidal',
      'norwegian',
      'daniels',
      'base',
    ])
    .default('threshold'),
  trainingDaysPerWeek: z.number().int().min(3).max(7).default(4),
  longRunDayOfWeek: z.number().int().min(0).max(6).default(0),
  initialWeeklyVolumeKm: z.number().min(5).max(300).optional(),
  includeStrength: z.boolean().optional(),
});

export const createBlockSchema = previewBlockSchema.extend({
  confirmRisk: z.boolean().optional(),
});

export const updateSessionSchema = z.object({
  notes: z.string().max(1000).nullable().optional(),
  status: z.enum(['scheduled', 'skipped', 'completed']).optional(),
});

export const resolveMissedSessionSchema = z.object({
  action: z.enum(['skip', 'shift', 'ignore']),
});

export const startPauseSchema = z.object({
  reason: z.enum(['injury', 'sick', 'busy']),
  plannedEndDate: z.string().regex(DATE_REGEX).nullable().optional(),
});

export const dailyCronSchema = z.object({
  date: z.string().regex(DATE_REGEX).optional(),
});

export class PreviewBlockDto {
  @ApiProperty({ type: String, example: 'Jakarta Half Marathon' })
  eventName!: string;

  @ApiProperty({ type: Number, example: 21097 })
  eventDistanceM!: number;

  @ApiProperty({ type: String, example: '2026-06-14' })
  eventDate!: string;

  @ApiPropertyOptional({ type: String, example: '2026-03-23' })
  startDate?: string;

  @ApiPropertyOptional({ type: Number, nullable: true, example: 6000 })
  targetTimeSec?: number | null;

  @ApiProperty({
    type: String,
    enum: [
      'threshold',
      'polarized',
      'pyramidal',
      'norwegian',
      'daniels',
      'base',
    ],
    default: 'threshold',
  })
  methodology!:
    | 'threshold'
    | 'polarized'
    | 'pyramidal'
    | 'norwegian'
    | 'daniels'
    | 'base';

  @ApiProperty({ type: Number, example: 4 })
  trainingDaysPerWeek!: number;

  @ApiProperty({ type: Number, example: 0 })
  longRunDayOfWeek!: number;

  @ApiPropertyOptional({ type: Number, example: 35 })
  initialWeeklyVolumeKm?: number;

  @ApiPropertyOptional({ type: Boolean, example: true })
  includeStrength?: boolean;
}

export class CreateBlockDto extends PreviewBlockDto {
  @ApiPropertyOptional({ type: Boolean, example: false })
  confirmRisk?: boolean;
}

export class UpdateSessionDto {
  @ApiPropertyOptional({ type: String, nullable: true })
  notes?: string | null;

  @ApiPropertyOptional({
    type: String,
    enum: ['scheduled', 'skipped', 'completed'],
  })
  status?: 'scheduled' | 'skipped' | 'completed';
}

export class ResolveMissedSessionDto {
  @ApiProperty({ type: String, enum: ['skip', 'shift', 'ignore'] })
  action!: 'skip' | 'shift' | 'ignore';
}

export class StartPauseDto {
  @ApiProperty({ type: String, enum: ['injury', 'sick', 'busy'] })
  reason!: 'injury' | 'sick' | 'busy';

  @ApiPropertyOptional({ type: String, nullable: true, example: '2026-04-01' })
  plannedEndDate?: string | null;
}

export class DailyCronDto {
  @ApiPropertyOptional({ type: String, example: '2026-03-24' })
  date?: string;
}
