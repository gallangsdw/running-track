import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

export const createGearSchema = z.object({
  type: z.enum(['shoe', 'apparel']),
  name: z.string().trim().min(1).max(120),
  brand: z.string().trim().min(1).max(80).nullable().optional(),
  maxDistanceM: z.number().positive().max(10_000_000).nullable().optional(),
  totalDistanceM: z.number().min(0).max(10_000_000).optional(),
  sessionTags: z.array(z.enum(['easy', 'speed', 'long'])).optional(),
  isDefault: z.boolean().optional(),
});

export const updateGearSchema = z.object({
  name: z.string().trim().min(1).max(120).optional(),
  brand: z.string().trim().min(1).max(80).nullable().optional(),
  maxDistanceM: z.number().positive().max(10_000_000).nullable().optional(),
  totalDistanceM: z.number().min(0).max(10_000_000).optional(),
  sessionTags: z.array(z.enum(['easy', 'speed', 'long'])).optional(),
  isDefault: z.boolean().optional(),
  isRetired: z.boolean().optional(),
});

export class CreateGearDto {
  @ApiProperty({ type: String, enum: ['shoe', 'apparel'] })
  type!: 'shoe' | 'apparel';

  @ApiProperty({ type: String, example: 'ASICS Novablast 4' })
  name!: string;

  @ApiPropertyOptional({ type: String, nullable: true, example: 'ASICS' })
  brand?: string | null;

  @ApiPropertyOptional({ type: Number, nullable: true, example: 800000 })
  maxDistanceM?: number | null;

  @ApiPropertyOptional({ type: Number, example: 0 })
  totalDistanceM?: number;

  @ApiPropertyOptional({
    type: [String],
    isArray: true,
    enum: ['easy', 'speed', 'long'],
    example: ['easy', 'long'],
  })
  sessionTags?: Array<'easy' | 'speed' | 'long'>;

  @ApiPropertyOptional({ type: Boolean, example: true })
  isDefault?: boolean;
}

export class UpdateGearDto {
  @ApiPropertyOptional({ type: String })
  name?: string;

  @ApiPropertyOptional({ type: String, nullable: true })
  brand?: string | null;

  @ApiPropertyOptional({ type: Number, nullable: true })
  maxDistanceM?: number | null;

  @ApiPropertyOptional({ type: Number })
  totalDistanceM?: number;

  @ApiPropertyOptional({
    type: [String],
    isArray: true,
    enum: ['easy', 'speed', 'long'],
  })
  sessionTags?: Array<'easy' | 'speed' | 'long'>;

  @ApiPropertyOptional({ type: Boolean })
  isDefault?: boolean;

  @ApiPropertyOptional({ type: Boolean })
  isRetired?: boolean;
}
