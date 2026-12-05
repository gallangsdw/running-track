import { randomBytes } from 'node:crypto';
import {
  BadRequestException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { and, desc, eq } from 'drizzle-orm';
import {
  decryptSecret,
  encryptSecret,
} from '../../common/crypto/encryption.util';
import { runInBackground } from '../../common/runtime/background.util';
import { DatabaseService } from '../../database/database.service';
import { syncJobs, userIntegrations } from '../../database/schema';
import { splitDateRanges } from './ingestion.utils';
import {
  ActivityIngestSummary,
  IngestionService,
} from './ingestion.service';
import { ProviderCredentials } from './providers/data-provider.interface';
import {
  FileImportParseError,
  FileImportProvider,
  UploadedImportFile,
} from './providers/file-import.provider';
import { IntervalsProvider } from './providers/intervals.provider';

const IMPORT_CHUNK_DAYS = 30;
const ACTIVITY_BATCH_SIZE = 20;

interface StoredIntervalsSecrets {
  apiKey?: string;
  accessToken?: string;
}

@Injectable()
export class IntegrationsService {
  private readonly logger = new Logger(IntegrationsService.name);

  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(ConfigService) private readonly configService: ConfigService,
    @Inject(IntervalsProvider) private readonly intervalsProvider: IntervalsProvider,
    @Inject(FileImportProvider) private readonly fileImportProvider: FileImportProvider,
    @Inject(IngestionService) private readonly ingestionService: IngestionService,
  ) {}

  async connectIntervals(
    userId: string,
    input: { athleteId: string; apiKey: string; importHistoryDays?: number },
  ): Promise<{
    provider: 'intervals_icu';
    athleteId: string;
    athleteName?: string;
    status: string;
    webhookSecret: string;
    initialSyncJobId: string;
  }> {
    const verified = await this.intervalsProvider.validateCredentials(
      input.athleteId,
      input.apiKey,
    );

    const encKey = this.getEncryptionKey();
    const encryptedCredentials = encryptSecret(
      JSON.stringify({ apiKey: input.apiKey.trim() } satisfies StoredIntervalsSecrets),
      encKey,
    );
    const webhookSecret = randomBytes(24).toString('hex');
    const db = this.databaseService.db;

    await db
      .insert(userIntegrations)
      .values({
        userId,
        provider: 'intervals_icu',
        athleteId: verified.athleteId,
        authMode: 'api_key',
        encryptedCredentials,
        webhookSecret,
        status: 'active',
        updatedAt: new Date(),
      })
      .onConflictDoUpdate({
        target: [userIntegrations.userId, userIntegrations.provider],
        set: {
          athleteId: verified.athleteId,
          authMode: 'api_key',
          encryptedCredentials,
          webhookSecret,
          status: 'active',
          updatedAt: new Date(),
        },
      });

    const [job] = await db
      .insert(syncJobs)
      .values({
        userId,
        type: 'initial_import',
        status: 'queued',
        totalItems: 0,
        processedItems: 0,
      })
      .returning({ id: syncJobs.id });

    const historyDays = Math.min(365, Math.max(1, input.importHistoryDays ?? 365));
    runInBackground(
      this.runInitialImportJob(
        userId,
        job.id,
        {
          athleteId: verified.athleteId,
          authMode: 'api_key',
          apiKey: input.apiKey.trim(),
        },
        historyDays,
      ),
    );

    return {
      provider: 'intervals_icu',
      athleteId: verified.athleteId,
      athleteName: verified.name,
      status: 'active',
      webhookSecret,
      initialSyncJobId: job.id,
    };
  }

  async disconnectIntervals(userId: string): Promise<{ disconnected: boolean }> {
    const db = this.databaseService.db;
    const deleted = await db
      .delete(userIntegrations)
      .where(
        and(
          eq(userIntegrations.userId, userId),
          eq(userIntegrations.provider, 'intervals_icu'),
        ),
      )
      .returning({ id: userIntegrations.id });

    return { disconnected: deleted.length > 0 };
  }

  async getStatus(userId: string): Promise<{
    connected: boolean;
    provider: 'intervals_icu';
    athleteId?: string;
    authMode?: string;
    status?: string;
    lastSyncAt?: Date | null;
    latestSyncJob?: typeof syncJobs.$inferSelect | null;
  }> {
    const db = this.databaseService.db;
    const [integration] = await db
      .select({
        athleteId: userIntegrations.athleteId,
        authMode: userIntegrations.authMode,
        status: userIntegrations.status,
        lastSyncAt: userIntegrations.lastSyncAt,
      })
      .from(userIntegrations)
      .where(
        and(
          eq(userIntegrations.userId, userId),
          eq(userIntegrations.provider, 'intervals_icu'),
        ),
      )
      .limit(1);

    const [latestSyncJob] = await db
      .select()
      .from(syncJobs)
      .where(eq(syncJobs.userId, userId))
      .orderBy(desc(syncJobs.updatedAt))
      .limit(1);

    if (!integration || integration.status === 'disconnected') {
      return {
        connected: false,
        provider: 'intervals_icu',
        latestSyncJob: latestSyncJob ?? null,
      };
    }

    return {
      connected: true,
      provider: 'intervals_icu',
      athleteId: integration.athleteId,
      authMode: integration.authMode,
      status: integration.status,
      lastSyncAt: integration.lastSyncAt,
      latestSyncJob: latestSyncJob ?? null,
    };
  }

  async triggerDeltaSync(
    userId: string,
    daysBack = 14,
  ): Promise<{
    summary: ActivityIngestSummary;
    wellnessDaysUpserted: number;
    stravaRestrictedCount: number;
    warnings: string[];
  }> {
    const credentials = await this.loadUserIntervalsCredentials(userId);
    const newest = new Date();
    const oldest = new Date(newest.getTime() - daysBack * 24 * 60 * 60 * 1000);
    const range = {
      oldest: oldest.toISOString().slice(0, 10),
      newest: newest.toISOString().slice(0, 10),
    };

    const fetched = await this.intervalsProvider.fetchActivities(credentials, range);
    const summary = await this.ingestionService.ingestActivities(
      userId,
      fetched.activities,
    );

    const wellness = await this.intervalsProvider.fetchWellness(credentials, range);
    const wellnessDaysUpserted = await this.ingestionService.ingestWellness(
      userId,
      wellness,
    );

    await this.databaseService.db
      .update(userIntegrations)
      .set({ lastSyncAt: new Date(), updatedAt: new Date() })
      .where(
        and(
          eq(userIntegrations.userId, userId),
          eq(userIntegrations.provider, 'intervals_icu'),
        ),
      );

    return {
      summary,
      wellnessDaysUpserted,
      stravaRestrictedCount: fetched.stravaRestrictedCount,
      warnings: fetched.warnings,
    };
  }

  async getSyncJob(
    userId: string,
    jobId: string,
  ): Promise<typeof syncJobs.$inferSelect> {
    const db = this.databaseService.db;
    const [job] = await db
      .select()
      .from(syncJobs)
      .where(and(eq(syncJobs.id, jobId), eq(syncJobs.userId, userId)))
      .limit(1);

    if (!job) {
      throw new NotFoundException('Sync job tidak ditemukan.');
    }

    return job;
  }

  async importFiles(
    userId: string,
    files: UploadedImportFile[],
  ): Promise<{
    jobId: string;
    parsedCount: number;
    summary: ActivityIngestSummary;
    errors: FileImportParseError[];
  }> {
    if (files.length === 0) {
      throw new BadRequestException('Minimal satu file (.fit/.tcx/.gpx/.zip) wajib diunggah.');
    }

    const db = this.databaseService.db;
    const [job] = await db
      .insert(syncJobs)
      .values({
        userId,
        type: 'file_import',
        status: 'running',
        totalItems: files.length,
        processedItems: 0,
      })
      .returning({ id: syncJobs.id });

    try {
      const parsed = await this.fileImportProvider.parseFiles(files);
      const summary = await this.ingestionService.ingestActivities(
        userId,
        parsed.activities,
      );

      await db
        .update(syncJobs)
        .set({
          status: 'done',
          totalItems: parsed.activities.length,
          processedItems: parsed.activities.length,
          errorMessage:
            parsed.errors.length > 0
              ? parsed.errors.map((e) => `${e.filename}: ${e.reason}`).join('; ')
              : null,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, job.id));

      return {
        jobId: job.id,
        parsedCount: parsed.activities.length,
        summary,
        errors: parsed.errors,
      };
    } catch (error) {
      await db
        .update(syncJobs)
        .set({
          status: 'failed',
          errorMessage: (error as Error).message,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, job.id));
      throw error;
    }
  }

  async handleIntervalsWebhook(
    headers: Record<string, string | string[] | undefined>,
    body: unknown,
  ): Promise<{ accepted: boolean; processedUsers: number }> {
    const payload = (body ?? {}) as {
      events?: Array<{
        athlete_id?: string | number;
        type?: string;
      }>;
      athlete_id?: string | number;
      type?: string;
    };

    const events = Array.isArray(payload.events)
      ? payload.events
      : payload.athlete_id
        ? [{ athlete_id: payload.athlete_id, type: payload.type ?? 'ACTIVITY_UPLOADED' }]
        : [];

    const relevantAthleteIds = new Set<string>();
    for (const evt of events) {
      const evtType = String(evt.type ?? '').toUpperCase();
      if (
        evt.athlete_id &&
        (!evtType ||
          evtType.includes('ACTIVITY') ||
          evtType.includes('WELLNESS'))
      ) {
        relevantAthleteIds.add(String(evt.athlete_id));
      }
    }

    if (relevantAthleteIds.size === 0) {
      return { accepted: true, processedUsers: 0 };
    }

    const db = this.databaseService.db;
    let processedUsers = 0;

    for (const athleteId of relevantAthleteIds) {
      const [integration] = await db
        .select()
        .from(userIntegrations)
        .where(
          and(
            eq(userIntegrations.provider, 'intervals_icu'),
            eq(userIntegrations.athleteId, athleteId),
            eq(userIntegrations.status, 'active'),
          ),
        )
        .limit(1);

      if (!integration || !integration.webhookSecret) {
        continue;
      }

      const valid = this.intervalsProvider.verifyWebhook(
        headers,
        integration.webhookSecret,
      );
      if (!valid) {
        throw new UnauthorizedException('Webhook secret Intervals.icu tidak valid.');
      }

      processedUsers += 1;
      runInBackground(
        this.triggerDeltaSync(integration.userId, 3).catch((error) => {
          this.logger.error(
            `Webhook sync gagal untuk user ${integration.userId}: ${(error as Error).message}`,
          );
        }),
      );
    }

    return { accepted: true, processedUsers };
  }

  private async runInitialImportJob(
    userId: string,
    jobId: string,
    credentials: ProviderCredentials,
    historyDays: number,
  ): Promise<void> {
    const db = this.databaseService.db;
    try {
      await db
        .update(syncJobs)
        .set({ status: 'running', updatedAt: new Date() })
        .where(eq(syncJobs.id, jobId));

      const newest = new Date();
      const oldest = new Date(
        newest.getTime() - historyDays * 24 * 60 * 60 * 1000,
      );
      const chunks = splitDateRanges(
        oldest.toISOString().slice(0, 10),
        newest.toISOString().slice(0, 10),
        IMPORT_CHUNK_DAYS,
      ).reverse(); // mulai dari yang terbaru agar user langsung melihat lari terkini

      let totalFound = 0;
      let processedCount = 0;
      const warnings = new Set<string>();

      for (const chunk of chunks) {
        const fetched = await this.intervalsProvider.fetchActivities(
          credentials,
          chunk,
        );
        for (const w of fetched.warnings) {
          warnings.add(w);
        }

        totalFound += fetched.activities.length;
        await db
          .update(syncJobs)
          .set({ totalItems: totalFound, updatedAt: new Date() })
          .where(eq(syncJobs.id, jobId));

        for (
          let offset = 0;
          offset < fetched.activities.length;
          offset += ACTIVITY_BATCH_SIZE
        ) {
          const batch = fetched.activities.slice(
            offset,
            offset + ACTIVITY_BATCH_SIZE,
          );
          await this.ingestionService.ingestActivities(userId, batch);
          processedCount += batch.length;

          await db
            .update(syncJobs)
            .set({ processedItems: processedCount, updatedAt: new Date() })
            .where(eq(syncJobs.id, jobId));
        }

        const wellness = await this.intervalsProvider.fetchWellness(
          credentials,
          chunk,
        );
        await this.ingestionService.ingestWellness(userId, wellness);
      }

      await db
        .update(userIntegrations)
        .set({ lastSyncAt: new Date(), updatedAt: new Date() })
        .where(
          and(
            eq(userIntegrations.userId, userId),
            eq(userIntegrations.provider, 'intervals_icu'),
          ),
        );

      await db
        .update(syncJobs)
        .set({
          status: 'done',
          totalItems: totalFound,
          processedItems: processedCount,
          errorMessage:
            warnings.size > 0 ? Array.from(warnings).join(' | ') : null,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, jobId));
    } catch (error) {
      this.logger.error(
        `Initial import job ${jobId} gagal: ${(error as Error).message}`,
      );
      await db
        .update(syncJobs)
        .set({
          status: 'failed',
          errorMessage: (error as Error).message,
          updatedAt: new Date(),
        })
        .where(eq(syncJobs.id, jobId));
    }
  }

  private async loadUserIntervalsCredentials(
    userId: string,
  ): Promise<ProviderCredentials> {
    const db = this.databaseService.db;
    const [integration] = await db
      .select()
      .from(userIntegrations)
      .where(
        and(
          eq(userIntegrations.userId, userId),
          eq(userIntegrations.provider, 'intervals_icu'),
          eq(userIntegrations.status, 'active'),
        ),
      )
      .limit(1);

    if (!integration) {
      throw new NotFoundException(
        'Akun Intervals.icu belum terhubung. Silakan hubungkan terlebih dahulu.',
      );
    }

    const decrypted = decryptSecret(
      integration.encryptedCredentials,
      this.getEncryptionKey(),
    );
    const parsed = JSON.parse(decrypted) as StoredIntervalsSecrets;

    return {
      athleteId: integration.athleteId,
      authMode: integration.authMode === 'oauth2' ? 'oauth2' : 'api_key',
      apiKey: parsed.apiKey,
      accessToken: parsed.accessToken,
    };
  }

  private getEncryptionKey(): string {
    const key = this.configService.get<string>('CREDENTIALS_ENCRYPTION_KEY')?.trim();
    if (!key) {
      throw new Error('CREDENTIALS_ENCRYPTION_KEY is not configured.');
    }
    return key;
  }
}
