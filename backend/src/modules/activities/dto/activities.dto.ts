import { ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

export const updateActivitySchema = z
  .object({
    title: z.string().trim().min(1).max(160).nullable().optional(),
    notes: z.string().max(2000).nullable().optional(),
    gearIds: z.array(z.string().uuid('ID gear harus berupa UUID valid')).max(10).optional(),
  })
  .refine(
    (data) =>
      data.title !== undefined ||
      data.notes !== undefined ||
      data.gearIds !== undefined,
    { message: 'Minimal satu field (title, notes, atau gearIds) wajib diisi' },
  );

export class UpdateActivityDto {
  @ApiPropertyOptional({
    type: String,
    nullable: true,
    example: 'Threshold Pagi GBK',
    description: 'Judul kustom aktivitas lari (null untuk kembali ke fallback otomatis)',
  })
  title?: string | null;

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
