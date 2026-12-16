import { sql } from 'drizzle-orm';
import {
  AnyPgColumn,
  boolean,
  date,
  doublePrecision,
  index,
  integer,
  jsonb,
  numeric,
  pgTable,
  primaryKey,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';

export interface HomeTilePrefs {
  visibleTiles?: string[];
  order?: string[];
}

export interface ZoneSecondsMap {
  z1: number;
  z2: number;
  z3: number;
  z4: number;
  z5: number;
  z5a?: number;
  z5b?: number;
  z5c?: number;
}

export interface ImpactFactor {
  metric: string;
  actual: string;
  threshold: string;
  status: 'pass' | 'good' | 'moderate' | 'warn' | 'high';
}

export interface ImpactAnalysisPayload {
  level: 'ringan' | 'sedang' | 'berat' | 'sangat_berat';
  level_label: string;
  verdict: 'on_plan' | 'harder' | 'below_target' | 'extra';
  verdict_label: string;
  headline: string;
  summary: string;
  recovery_hours: number;
  is_estimated: boolean;
  drift_annotation?: {
    detected: boolean;
    km_mark?: number;
    note?: string;
  };
  factors: ImpactFactor[];
}

export interface StreamPreviewPayload {
  sampleCount: number;
  timeSec: number[];
  paceSec: Array<number | null>;
  hr: Array<number | null>;
  altM: Array<number | null>;
  lat?: Array<number | null>;
  lng?: Array<number | null>;
}

/** 1. Akun pengguna Running Track (Email/Password atau Google Sign-In). */
export const users = pgTable('users', {
  id: uuid('id').defaultRandom().primaryKey(),
  email: text('email').notNull().unique(),
  passwordHash: text('password_hash'),
  googleSub: text('google_sub').unique(),
  name: text('name').notNull(),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

/** 2. Koneksi provider eksternal (Intervals.icu API Key / OAuth 2.0) terenkripsi. */
export const userIntegrations = pgTable(
  'user_integrations',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    provider: text('provider').notNull(), // 'intervals_icu'
    athleteId: text('athlete_id').notNull(),
    authMode: text('auth_mode').notNull(), // 'api_key' | 'oauth2'
    encryptedCredentials: text('encrypted_credentials').notNull(),
    webhookSecret: text('webhook_secret'),
    lastSyncAt: timestamp('last_sync_at', { withTimezone: true }),
    status: text('status').notNull().default('active'), // 'active' | 'error' | 'disconnected'
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex('user_integrations_user_provider_uidx').on(table.userId, table.provider),
  ],
);

/** 3. Pengaturan zona latihan, nilai threshold, tema, dan preferensi tile Beranda. */
export const userTrainingSettings = pgTable('user_training_settings', {
  userId: uuid('user_id')
    .primaryKey()
    .references(() => users.id, { onDelete: 'cascade' }),
  zoneModel: text('zone_model').notNull().default('hr_zones'), // 'hr_zones' | 'threshold_pace' | 'daniels_vdot' | 'event_based'
  thresholdPaceSec: integer('threshold_pace_sec'),
  lthr: integer('lthr'),
  hrMax: integer('hr_max'),
  vdot: numeric('vdot', { precision: 5, scale: 2 }),
  targetRaceDistanceM: integer('target_race_distance_m'),
  targetRaceTimeSec: integer('target_race_time_sec'),
  weeklyTargetDistanceM: integer('weekly_target_distance_m'),
  theme: text('theme').notNull().default('dark'), // 'dark' | 'light'
  homeTilePrefs: jsonb('home_tile_prefs').$type<HomeTilePrefs>(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

/** 4. Ringkasan aktivitas lari hasil normalisasi & kalkulasi Metrics + Impact Engine. */
export const activities = pgTable(
  'activities',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    externalSource: text('external_source').notNull(), // 'intervals_icu' | 'file_import' | 'health_connect'
    externalId: text('external_id').notNull(),
    sportType: text('sport_type').notNull().default('Run'), // 'Run' | 'TrailRun' | 'VirtualRun' | 'Strength'
    title: text('title'),
    startedAt: timestamp('started_at', { withTimezone: true }).notNull(),
    distanceM: doublePrecision('distance_m').notNull(),
    elapsedSec: integer('elapsed_sec').notNull(),
    movingSec: integer('moving_sec').notNull(),
    avgPaceSec: doublePrecision('avg_pace_sec'),
    gapSec: doublePrecision('gap_sec'),
    ngpSec: doublePrecision('ngp_sec'),
    avgHr: integer('avg_hr'),
    maxHr: integer('max_hr'),
    elevGainM: doublePrecision('elev_gain_m'),
    avgCadence: integer('avg_cadence'),
    rtss: numeric('rtss', { precision: 7, scale: 2 }),
    hrtss: numeric('hrtss', { precision: 7, scale: 2 }),
    hrDriftPct: numeric('hr_drift_pct', { precision: 6, scale: 2 }),
    efficiencyFactor: numeric('efficiency_factor', { precision: 6, scale: 4 }),
    zoneSeconds: jsonb('zone_seconds').$type<ZoneSecondsMap>(),
    impactAnalysis: jsonb('impact_analysis').$type<ImpactAnalysisPayload>(),
    streamR2Key: text('stream_r2_key'),
    streamPreview: jsonb('stream_preview').$type<StreamPreviewPayload>(),
    isEstimated: boolean('is_estimated').notNull().default(false),
    matchStatus: text('match_status').notNull().default('unlinked'), // 'unlinked' | 'linked' | 'extra'
    plannedSessionId: uuid('planned_session_id').references(
      (): AnyPgColumn => plannedSessions.id,
      { onDelete: 'set null' },
    ),
    notes: text('notes'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex('activities_user_source_ext_uidx').on(
      table.userId,
      table.externalSource,
      table.externalId,
    ),
    index('activities_user_started_at_idx').on(table.userId, table.startedAt),
  ],
);

/** 5. Split / lap per kilometer atau lap manual untuk Detail Activity. */
export const activityLaps = pgTable(
  'activity_laps',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    activityId: uuid('activity_id')
      .notNull()
      .references(() => activities.id, { onDelete: 'cascade' }),
    lapIndex: integer('lap_index').notNull(),
    distanceM: doublePrecision('distance_m').notNull(),
    durationSec: integer('duration_sec').notNull(),
    avgPaceSec: doublePrecision('avg_pace_sec'),
    avgHr: integer('avg_hr'),
    elevGainM: doublePrecision('elev_gain_m'),
    avgCadence: integer('avg_cadence'),
  },
  (table) => [index('activity_laps_activity_idx').on(table.activityId, table.lapIndex)],
);

/** 6. Rekor Personal Best otomatis per bucket jarak (1K, 5K, 10K, HM, FM). */
export const personalBests = pgTable(
  'personal_bests',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    distanceBucket: text('distance_bucket').notNull(), // '1k' | '5k' | '10k' | 'hm' | 'fm'
    activityId: uuid('activity_id')
      .notNull()
      .references(() => activities.id, { onDelete: 'cascade' }),
    elapsedSec: integer('elapsed_sec').notNull(),
    achievedAt: timestamp('achieved_at', { withTimezone: true }).notNull(),
  },
  (table) => [
    uniqueIndex('personal_bests_user_bucket_uidx').on(table.userId, table.distanceBucket),
  ],
);

/** 7. Agregat harian wellness (dari Intervals.icu) + kurva CTL/ATL/TSB & Readiness. */
export const dailyWellness = pgTable(
  'daily_wellness',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    date: date('date').notNull(),
    sleepScore: integer('sleep_score'),
    sleepSec: integer('sleep_sec'),
    rhr: integer('rhr'),
    vo2max: numeric('vo2max', { precision: 5, scale: 2 }),
    hrvRmssd: numeric('hrv_rmssd', { precision: 6, scale: 2 }),
    dailyLoad: numeric('daily_load', { precision: 7, scale: 2 }).notNull().default('0'),
    ctl: numeric('ctl', { precision: 7, scale: 2 }),
    atl: numeric('atl', { precision: 7, scale: 2 }),
    tsb: numeric('tsb', { precision: 7, scale: 2 }),
    readinessScore: integer('readiness_score'),
    readinessStatus: text('readiness_status'), // 'optimal' | 'cukup' | 'perlu_pulih'
    recoveryHoursEod: numeric('recovery_hours_eod', { precision: 5, scale: 1 }),
  },
  (table) => [uniqueIndex('daily_wellness_user_date_uidx').on(table.userId, table.date)],
);

/** 8. Blok program latihan menuju event/race target. */
export const trainingBlocks = pgTable(
  'training_blocks',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    eventName: text('event_name').notNull(),
    eventDistanceM: integer('event_distance_m').notNull(),
    eventDate: date('event_date').notNull(),
    targetTimeSec: integer('target_time_sec'),
    methodology: text('methodology').notNull().default('threshold'), // 'threshold' | 'polarized' | 'pyramidal' | 'norwegian' | 'daniels' | 'base'
    status: text('status').notNull().default('active'), // 'active' | 'recovery' | 'completed' | 'cancelled'
    recoveryEndDate: date('recovery_end_date'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [
    uniqueIndex('training_blocks_one_active_per_user_uidx')
      .on(table.userId)
      .where(sql`status IN ('active', 'recovery')`),
  ],
);

/** 9. Jadwal sesi latihan harian di dalam sebuah Training Block. */
export const plannedSessions = pgTable(
  'planned_sessions',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    blockId: uuid('block_id')
      .notNull()
      .references(() => trainingBlocks.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    scheduledDate: date('scheduled_date').notNull(),
    phase: text('phase').notNull(), // 'base' | 'build' | 'peak' | 'taper' | 'recovery'
    sessionType: text('session_type').notNull(), // 'easy' | 'threshold' | 'interval' | 'long' | 'rest' | 'race'
    title: text('title').notNull(),
    targetDistanceM: integer('target_distance_m'),
    targetDurationSec: integer('target_duration_sec'),
    targetPaceMinSec: integer('target_pace_min_sec'),
    targetPaceMaxSec: integer('target_pace_max_sec'),
    targetHrMin: integer('target_hr_min'),
    targetHrMax: integer('target_hr_max'),
    targetLoad: numeric('target_load', { precision: 7, scale: 2 }),
    segments: jsonb('segments').$type<Array<Record<string, unknown>>>(),
    notes: text('notes'),
    status: text('status').notNull().default('scheduled'), // 'scheduled' | 'completed' | 'shifted' | 'skipped' | 'needs_confirmation'
    linkedActivityId: uuid('linked_activity_id').references(
      (): AnyPgColumn => activities.id,
      { onDelete: 'set null' },
    ),
  },
  (table) => [index('planned_sessions_user_date_idx').on(table.userId, table.scheduledDate)],
);

/** 10. Snapshot revisi jadwal sebelum auto-shift untuk mendukung Undo 1 klik. */
export const planRevisions = pgTable('plan_revisions', {
  id: uuid('id').defaultRandom().primaryKey(),
  blockId: uuid('block_id')
    .notNull()
    .references(() => trainingBlocks.id, { onDelete: 'cascade' }),
  reason: text('reason').notNull(),
  snapshotSessions: jsonb('snapshot_sessions')
    .$type<Array<Record<string, unknown>>>()
    .notNull(),
  isUndone: boolean('is_undone').notNull().default(false),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
});

/** 11. Periode Mode Jeda manual (cedera/sakit/sibuk) yang membekukan target plan. */
export const pausePeriods = pgTable('pause_periods', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  blockId: uuid('block_id').references(() => trainingBlocks.id, {
    onDelete: 'set null',
  }),
  reason: text('reason').notNull(), // 'injury' | 'sick' | 'busy'
  startedAt: timestamp('started_at', { withTimezone: true }).defaultNow().notNull(),
  plannedEndDate: date('planned_end_date'),
  endedAt: timestamp('ended_at', { withTimezone: true }),
});

/** 12. Inventaris Gear MVP (sepatu lari & pakaian dengan tag tipe sesi). */
export const gears = pgTable('gears', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  type: text('type').notNull(), // 'shoe' | 'apparel'
  name: text('name').notNull(),
  brand: text('brand'),
  totalDistanceM: doublePrecision('total_distance_m').notNull().default(0),
  maxDistanceM: doublePrecision('max_distance_m'),
  sessionTags: text('session_tags').array().notNull().default(sql`'{}'::text[]`),
  isDefault: boolean('is_default').notNull().default(false),
  isRetired: boolean('is_retired').notNull().default(false),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
});

/** 13. Relasi many-to-many antara aktivitas lari dan gear yang dipakai. */
export const activityGears = pgTable(
  'activity_gears',
  {
    activityId: uuid('activity_id')
      .notNull()
      .references(() => activities.id, { onDelete: 'cascade' }),
    gearId: uuid('gear_id')
      .notNull()
      .references(() => gears.id, { onDelete: 'cascade' }),
  },
  (table) => [primaryKey({ columns: [table.activityId, table.gearId] })],
);

/** 14. Pelacakan progres job latar (impor riwayat, file upload, recalculate zona). */
export const syncJobs = pgTable('sync_jobs', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id')
    .notNull()
    .references(() => users.id, { onDelete: 'cascade' }),
  type: text('type').notNull(), // 'initial_import' | 'file_import' | 'recalculate'
  status: text('status').notNull().default('queued'), // 'queued' | 'running' | 'done' | 'failed'
  totalItems: integer('total_items').notNull().default(0),
  processedItems: integer('processed_items').notNull().default(0),
  errorMessage: text('error_message'),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
});

/** 15. Sesi refresh token berotasi untuk autentikasi JWT + revokasi logout. */
export const authSessions = pgTable(
  'auth_sessions',
  {
    id: uuid('id').defaultRandom().primaryKey(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    tokenHash: text('token_hash').notNull().unique(),
    expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
    revokedAt: timestamp('revoked_at', { withTimezone: true }),
    replacedBySessionId: uuid('replaced_by_session_id'),
    createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  },
  (table) => [index('auth_sessions_user_idx').on(table.userId)],
);
