CREATE TABLE "activities" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"external_source" text NOT NULL,
	"external_id" text NOT NULL,
	"started_at" timestamp with time zone NOT NULL,
	"distance_m" double precision NOT NULL,
	"elapsed_sec" integer NOT NULL,
	"moving_sec" integer NOT NULL,
	"avg_pace_sec" double precision,
	"gap_sec" double precision,
	"ngp_sec" double precision,
	"avg_hr" integer,
	"max_hr" integer,
	"elev_gain_m" double precision,
	"avg_cadence" integer,
	"rtss" numeric(7, 2),
	"hrtss" numeric(7, 2),
	"hr_drift_pct" numeric(6, 2),
	"efficiency_factor" numeric(6, 4),
	"zone_seconds" jsonb,
	"impact_analysis" jsonb,
	"stream_r2_key" text,
	"stream_preview" jsonb,
	"is_estimated" boolean DEFAULT false NOT NULL,
	"match_status" text DEFAULT 'unlinked' NOT NULL,
	"planned_session_id" uuid,
	"notes" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "activity_gears" (
	"activity_id" uuid NOT NULL,
	"gear_id" uuid NOT NULL,
	CONSTRAINT "activity_gears_activity_id_gear_id_pk" PRIMARY KEY("activity_id","gear_id")
);
--> statement-breakpoint
CREATE TABLE "activity_laps" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"activity_id" uuid NOT NULL,
	"lap_index" integer NOT NULL,
	"distance_m" double precision NOT NULL,
	"duration_sec" integer NOT NULL,
	"avg_pace_sec" double precision,
	"avg_hr" integer,
	"elev_gain_m" double precision,
	"avg_cadence" integer
);
--> statement-breakpoint
CREATE TABLE "daily_wellness" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"date" date NOT NULL,
	"sleep_score" integer,
	"sleep_sec" integer,
	"rhr" integer,
	"vo2max" numeric(5, 2),
	"hrv_rmssd" numeric(6, 2),
	"daily_load" numeric(7, 2) DEFAULT '0' NOT NULL,
	"ctl" numeric(7, 2),
	"atl" numeric(7, 2),
	"tsb" numeric(7, 2),
	"readiness_score" integer,
	"readiness_status" text,
	"recovery_hours_eod" numeric(5, 1)
);
--> statement-breakpoint
CREATE TABLE "gears" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"type" text NOT NULL,
	"name" text NOT NULL,
	"brand" text,
	"total_distance_m" double precision DEFAULT 0 NOT NULL,
	"max_distance_m" double precision,
	"session_tags" text[] DEFAULT '{}'::text[] NOT NULL,
	"is_default" boolean DEFAULT false NOT NULL,
	"is_retired" boolean DEFAULT false NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "pause_periods" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"block_id" uuid,
	"reason" text NOT NULL,
	"started_at" timestamp with time zone DEFAULT now() NOT NULL,
	"planned_end_date" date,
	"ended_at" timestamp with time zone
);
--> statement-breakpoint
CREATE TABLE "personal_bests" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"distance_bucket" text NOT NULL,
	"activity_id" uuid NOT NULL,
	"elapsed_sec" integer NOT NULL,
	"achieved_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
CREATE TABLE "plan_revisions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"block_id" uuid NOT NULL,
	"reason" text NOT NULL,
	"snapshot_sessions" jsonb NOT NULL,
	"is_undone" boolean DEFAULT false NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "planned_sessions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"block_id" uuid NOT NULL,
	"user_id" uuid NOT NULL,
	"scheduled_date" date NOT NULL,
	"phase" text NOT NULL,
	"session_type" text NOT NULL,
	"title" text NOT NULL,
	"target_distance_m" integer,
	"target_duration_sec" integer,
	"target_pace_min_sec" integer,
	"target_pace_max_sec" integer,
	"target_hr_min" integer,
	"target_hr_max" integer,
	"target_load" numeric(7, 2),
	"segments" jsonb,
	"notes" text,
	"status" text DEFAULT 'scheduled' NOT NULL,
	"linked_activity_id" uuid
);
--> statement-breakpoint
CREATE TABLE "sync_jobs" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"type" text NOT NULL,
	"status" text DEFAULT 'queued' NOT NULL,
	"total_items" integer DEFAULT 0 NOT NULL,
	"processed_items" integer DEFAULT 0 NOT NULL,
	"error_message" text,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "training_blocks" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"event_name" text NOT NULL,
	"event_distance_m" integer NOT NULL,
	"event_date" date NOT NULL,
	"target_time_sec" integer,
	"methodology" text DEFAULT 'threshold' NOT NULL,
	"status" text DEFAULT 'active' NOT NULL,
	"recovery_end_date" date,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "user_integrations" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"provider" text NOT NULL,
	"athlete_id" text NOT NULL,
	"auth_mode" text NOT NULL,
	"encrypted_credentials" text NOT NULL,
	"webhook_secret" text,
	"last_sync_at" timestamp with time zone,
	"status" text DEFAULT 'active' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "user_training_settings" (
	"user_id" uuid PRIMARY KEY NOT NULL,
	"zone_model" text DEFAULT 'threshold_pace' NOT NULL,
	"threshold_pace_sec" integer,
	"lthr" integer,
	"hr_max" integer,
	"vdot" numeric(5, 2),
	"target_race_distance_m" integer,
	"target_race_time_sec" integer,
	"theme" text DEFAULT 'dark' NOT NULL,
	"home_tile_prefs" jsonb,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "users" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"email" text NOT NULL,
	"password_hash" text,
	"google_sub" text,
	"name" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "users_email_unique" UNIQUE("email"),
	CONSTRAINT "users_google_sub_unique" UNIQUE("google_sub")
);
--> statement-breakpoint
ALTER TABLE "activities" ADD CONSTRAINT "activities_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "activities" ADD CONSTRAINT "activities_planned_session_id_planned_sessions_id_fk" FOREIGN KEY ("planned_session_id") REFERENCES "public"."planned_sessions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "activity_gears" ADD CONSTRAINT "activity_gears_activity_id_activities_id_fk" FOREIGN KEY ("activity_id") REFERENCES "public"."activities"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "activity_gears" ADD CONSTRAINT "activity_gears_gear_id_gears_id_fk" FOREIGN KEY ("gear_id") REFERENCES "public"."gears"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "activity_laps" ADD CONSTRAINT "activity_laps_activity_id_activities_id_fk" FOREIGN KEY ("activity_id") REFERENCES "public"."activities"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "daily_wellness" ADD CONSTRAINT "daily_wellness_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "gears" ADD CONSTRAINT "gears_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "pause_periods" ADD CONSTRAINT "pause_periods_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "pause_periods" ADD CONSTRAINT "pause_periods_block_id_training_blocks_id_fk" FOREIGN KEY ("block_id") REFERENCES "public"."training_blocks"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "personal_bests" ADD CONSTRAINT "personal_bests_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "personal_bests" ADD CONSTRAINT "personal_bests_activity_id_activities_id_fk" FOREIGN KEY ("activity_id") REFERENCES "public"."activities"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "plan_revisions" ADD CONSTRAINT "plan_revisions_block_id_training_blocks_id_fk" FOREIGN KEY ("block_id") REFERENCES "public"."training_blocks"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "planned_sessions" ADD CONSTRAINT "planned_sessions_block_id_training_blocks_id_fk" FOREIGN KEY ("block_id") REFERENCES "public"."training_blocks"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "planned_sessions" ADD CONSTRAINT "planned_sessions_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "planned_sessions" ADD CONSTRAINT "planned_sessions_linked_activity_id_activities_id_fk" FOREIGN KEY ("linked_activity_id") REFERENCES "public"."activities"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "sync_jobs" ADD CONSTRAINT "sync_jobs_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "training_blocks" ADD CONSTRAINT "training_blocks_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_integrations" ADD CONSTRAINT "user_integrations_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_training_settings" ADD CONSTRAINT "user_training_settings_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "activities_user_source_ext_uidx" ON "activities" USING btree ("user_id","external_source","external_id");--> statement-breakpoint
CREATE INDEX "activities_user_started_at_idx" ON "activities" USING btree ("user_id","started_at");--> statement-breakpoint
CREATE INDEX "activity_laps_activity_idx" ON "activity_laps" USING btree ("activity_id","lap_index");--> statement-breakpoint
CREATE UNIQUE INDEX "daily_wellness_user_date_uidx" ON "daily_wellness" USING btree ("user_id","date");--> statement-breakpoint
CREATE UNIQUE INDEX "personal_bests_user_bucket_uidx" ON "personal_bests" USING btree ("user_id","distance_bucket");--> statement-breakpoint
CREATE INDEX "planned_sessions_user_date_idx" ON "planned_sessions" USING btree ("user_id","scheduled_date");--> statement-breakpoint
CREATE UNIQUE INDEX "training_blocks_one_active_per_user_uidx" ON "training_blocks" USING btree ("user_id") WHERE status IN ('active', 'recovery');--> statement-breakpoint
CREATE UNIQUE INDEX "user_integrations_user_provider_uidx" ON "user_integrations" USING btree ("user_id","provider");