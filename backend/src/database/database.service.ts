import { Inject, Injectable, Logger, OnModuleDestroy } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { drizzle, PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import * as schema from './schema';

/**
 * Mengelola koneksi PostgreSQL (Neon / VPS) secara lazy agar app tetap bisa
 * booting untuk unit test atau health check saat DATABASE_URL belum dikonfigurasi.
 */
@Injectable()
export class DatabaseService implements OnModuleDestroy {
  private readonly logger = new Logger(DatabaseService.name);
  private client: postgres.Sql | null = null;
  private dbInstance: PostgresJsDatabase<typeof schema> | null = null;

  constructor(
    @Inject(ConfigService) private readonly configService: ConfigService,
  ) {}

  isConfigured(): boolean {
    const url = this.configService.get<string>('DATABASE_URL');
    return Boolean(url && url.trim().length > 0);
  }

  get db(): PostgresJsDatabase<typeof schema> {
    if (this.dbInstance) {
      return this.dbInstance;
    }

    const connectionString = this.configService.get<string>('DATABASE_URL');
    if (!connectionString) {
      throw new Error(
        'DATABASE_URL is not configured. Copy backend/.env.example to .env first.',
      );
    }

    const isServerless = process.env.VERCEL === '1';
    this.client = postgres(connectionString, {
      max: isServerless ? 2 : 5,
      idle_timeout: isServerless ? 10 : 20,
      connect_timeout: 10,
      ...(isServerless ? { prepare: false } : {}),
    });
    this.dbInstance = drizzle(this.client, { schema });
    this.logger.log('PostgreSQL client initialized.');
    return this.dbInstance;
  }

  async onModuleDestroy(): Promise<void> {
    if (this.client) {
      await this.client.end({ timeout: 5 });
      this.client = null;
      this.dbInstance = null;
    }
  }
}
