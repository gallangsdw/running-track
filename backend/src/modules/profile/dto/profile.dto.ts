import { ApiPropertyOptional } from '@nestjs/swagger';
import { z } from 'zod';

export const homeTilePrefsSchema = z.object({
  visibleTiles: z.array(z.string()).max(10).optional(),
  order: z.array(z.string()).max(10).optional(),
});

export const updateProfileSettingsSchema = z.object({
  zoneModel: z
    .enum(['threshold_pace', 'daniels_vdot', 'event_based', 'hr_zones'])
    .optional(),
  thresholdPaceSec: z.number().min(121).max(720).nullable().optional(),
  lthr: z.number().min(90).max(220).nullable().optional(),
  hrMax: z.number().min(110).max(240).nullable().optional(),
  vdot: z.number().min(20).max(85).nullable().optional(),
  targetRaceDistanceM: z.number().min(400).max(200000).nullable().optional(),
  targetRaceTimeSec: z.number().min(60).max(86400).nullable().optional(),
  weeklyTargetDistanceM: z
    .number()
    .int()
    .min(5000)
    .max(300000)
    .nullable()
    .optional(),
  theme: z.enum(['dark', 'light']).optional(),
  homeTilePrefs: homeTilePrefsSchema.nullable().optional(),
});

export class HomeTilePrefsDto {
  @ApiPropertyOptional({
    type: [String],
    isArray: true,
    example: ['recovery_hours', 'readiness', 'training_load', 'sleep_score'],
  })
  visibleTiles?: string[];

  @ApiPropertyOptional({
    type: [String],
    isArray: true,
    example: ['recovery_hours', 'readiness', 'training_load', 'sleep_score'],
  })
  order?: string[];
}

export class UpdateProfileSettingsDto {
  @ApiPropertyOptional({
    type: String,
    enum: ['threshold_pace', 'daniels_vdot', 'event_based', 'hr_zones'],
    example: 'threshold_pace',
  })
  zoneModel?: 'threshold_pace' | 'daniels_vdot' | 'event_based' | 'hr_zones';

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 285,
    description: 'Threshold pace dalam detik per kilometer (mis. 285 = 4:45/km)',
  })
  thresholdPaceSec?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 170,
    description: 'Lactate Threshold Heart Rate (bpm)',
  })
  lthr?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 192,
    description: 'Heart Rate Maksimum (bpm)',
  })
  hrMax?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 48.5,
    description: 'Nilai VDOT (untuk model Daniels / VDOT)',
  })
  vdot?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 10000,
    description: 'Jarak race target dalam meter (untuk model Event-based / VDOT)',
  })
  targetRaceDistanceM?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 2700,
    description: 'Waktu race target dalam detik',
  })
  targetRaceTimeSec?: number | null;

  @ApiPropertyOptional({
    type: Number,
    nullable: true,
    example: 25000,
    description: 'Target jarak mingguan Mode Free dalam meter (null = otomatis)',
  })
  weeklyTargetDistanceM?: number | null;

  @ApiPropertyOptional({
    type: String,
    enum: ['dark', 'light'],
    example: 'dark',
  })
  theme?: 'dark' | 'light';

  @ApiPropertyOptional({
    type: HomeTilePrefsDto,
    nullable: true,
  })
  homeTilePrefs?: HomeTilePrefsDto | null;
}
