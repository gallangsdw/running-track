import { ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

export const updateActivitySchema = z
  .object({
    notes: z.string().max(2000).nullable().optional(),
    gearIds: z.array(z.string().uuid('ID gear harus berupa UUID valid')).max(10).optional(),
  })
  .refine(
    (data) => data.notes !== undefined || data.gearIds !== undefined,
    { message: 'Minimal satu field (notes atau gearIds) wajib diisi' },
  );

export class UpdateActivityDto {
  @ApiPropertyOptional({
    type: String,
    nullable: true,
    example: 'Track terasa ringan meski udara lembap.',
    description: 'Catatan pribadi pelari untuk sesi aktivitas ini',
  })
  notes?: string | null;

  @ApiPropertyOptional({
    type: [String],
    isArray: true,
    example: ['550e8400-e29b-41d4-a716-446655440000'],
    description: 'Daftar UUID gear (sepatu/pakaian) yang dipakai pada aktivitas ini',
  })
  gearIds?: string[];
}
