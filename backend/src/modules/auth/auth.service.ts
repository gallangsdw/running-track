import { createHash, randomUUID } from 'node:crypto';
import {
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { and, eq, isNull } from 'drizzle-orm';
import { OAuth2Client } from 'google-auth-library';
import * as jwt from 'jsonwebtoken';
import { DatabaseService } from '../../database/database.service';
import { authSessions, userTrainingSettings, users } from '../../database/schema';
import { hashPassword, verifyPassword } from './password.util';

const ACCESS_TOKEN_TTL_SEC = 15 * 60; // 15 menit
const REFRESH_TOKEN_TTL_SEC = 30 * 24 * 60 * 60; // 30 hari

export interface AuthenticatedUser {
  userId: string;
  email: string;
}

export interface AuthUserSummary {
  id: string;
  email: string;
  name: string;
  createdAt: Date;
}

export interface AuthTokenResponse {
  accessToken: string;
  refreshToken: string;
  tokenType: 'Bearer';
  expiresInSec: number;
  user: AuthUserSummary;
}

interface JwtPayloadClaims {
  sub: string;
  email: string;
  type: 'access' | 'refresh';
  jti?: string;
}

@Injectable()
export class AuthService {
  private googleClient: OAuth2Client | null = null;

  constructor(
    @Inject(DatabaseService) private readonly databaseService: DatabaseService,
    @Inject(ConfigService) private readonly configService: ConfigService,
  ) {}

  async register(input: {
    email: string;
    password: string;
    name: string;
  }): Promise<AuthTokenResponse> {
    const email = input.email.trim().toLowerCase();
    const db = this.databaseService.db;

    const existing = await db
      .select({ id: users.id })
      .from(users)
      .where(eq(users.email, email))
      .limit(1);

    if (existing.length > 0) {
      throw new ConflictException('Email sudah terdaftar.');
    }

    const passwordHash = await hashPassword(input.password);

    const createdUser = await db.transaction(async (tx) => {
      const [user] = await tx
        .insert(users)
        .values({
          email,
          passwordHash,
          name: input.name.trim(),
        })
        .returning({
          id: users.id,
          email: users.email,
          name: users.name,
          createdAt: users.createdAt,
        });

      await tx.insert(userTrainingSettings).values({
        userId: user.id,
        zoneModel: 'threshold_pace',
        theme: 'dark',
      });

      return user;
    });

    return this.issueSessionTokens(createdUser);
  }

  async login(input: {
    email: string;
    password: string;
  }): Promise<AuthTokenResponse> {
    const email = input.email.trim().toLowerCase();
    const db = this.databaseService.db;

    const [user] = await db
      .select({
        id: users.id,
        email: users.email,
        name: users.name,
        passwordHash: users.passwordHash,
        createdAt: users.createdAt,
      })
      .from(users)
      .where(eq(users.email, email))
      .limit(1);

    if (!user || !user.passwordHash) {
      throw new UnauthorizedException('Email atau password salah.');
    }

    const valid = await verifyPassword(input.password, user.passwordHash);
    if (!valid) {
      throw new UnauthorizedException('Email atau password salah.');
    }

    return this.issueSessionTokens({
      id: user.id,
      email: user.email,
      name: user.name,
      createdAt: user.createdAt,
    });
  }

  async googleSignIn(input: { idToken: string }): Promise<AuthTokenResponse> {
    const googleClientId = this.configService.get<string>('GOOGLE_CLIENT_ID')?.trim();
    if (!googleClientId) {
      throw new ServiceUnavailableException(
        'Google Sign-In belum dikonfigurasi pada server (GOOGLE_CLIENT_ID kosong).',
      );
    }

    if (!this.googleClient) {
      this.googleClient = new OAuth2Client(googleClientId);
    }

    let payload;
    try {
      const ticket = await this.googleClient.verifyIdToken({
        idToken: input.idToken,
        audience: googleClientId,
      });
      payload = ticket.getPayload();
    } catch {
      throw new UnauthorizedException('Google ID token tidak valid.');
    }

    if (!payload?.sub || !payload?.email) {
      throw new UnauthorizedException('Klaim profil Google tidak lengkap.');
    }

    const email = payload.email.trim().toLowerCase();
    const googleSub = payload.sub;
    const displayName = payload.name?.trim() || email.split('@')[0];
    const db = this.databaseService.db;

    const existingBySub = await db
      .select({
        id: users.id,
        email: users.email,
        name: users.name,
        googleSub: users.googleSub,
        createdAt: users.createdAt,
      })
      .from(users)
      .where(eq(users.googleSub, googleSub))
      .limit(1);

    let userRecord = existingBySub[0];

    if (!userRecord) {
      const existingByEmail = await db
        .select({
          id: users.id,
          email: users.email,
          name: users.name,
          googleSub: users.googleSub,
          createdAt: users.createdAt,
        })
        .from(users)
        .where(eq(users.email, email))
        .limit(1);

      if (existingByEmail[0]) {
        const [updated] = await db
          .update(users)
          .set({ googleSub, updatedAt: new Date() })
          .where(eq(users.id, existingByEmail[0].id))
          .returning({
            id: users.id,
            email: users.email,
            name: users.name,
            googleSub: users.googleSub,
            createdAt: users.createdAt,
          });
        userRecord = updated;
      } else {
        userRecord = await db.transaction(async (tx) => {
          const [created] = await tx
            .insert(users)
            .values({
              email,
              googleSub,
              name: displayName,
            })
            .returning({
              id: users.id,
              email: users.email,
              name: users.name,
              googleSub: users.googleSub,
              createdAt: users.createdAt,
            });

          await tx.insert(userTrainingSettings).values({
            userId: created.id,
            zoneModel: 'threshold_pace',
            theme: 'dark',
          });

          return created;
        });
      }
    }

    return this.issueSessionTokens({
      id: userRecord.id,
      email: userRecord.email,
      name: userRecord.name,
      createdAt: userRecord.createdAt,
    });
  }

  async refresh(refreshToken: string): Promise<AuthTokenResponse> {
    const claims = this.verifyJwt(refreshToken, 'refresh');
    const tokenHash = this.hashToken(refreshToken);
    const db = this.databaseService.db;

    const [session] = await db
      .select()
      .from(authSessions)
      .where(eq(authSessions.tokenHash, tokenHash))
      .limit(1);

    if (!session) {
      throw new UnauthorizedException('Sesi refresh token tidak ditemukan.');
    }

    // Reuse detection: token yang sudah direvokasi dipakai ulang -> cabut semua sesi aktif user
    if (session.revokedAt !== null) {
      await db
        .update(authSessions)
        .set({ revokedAt: new Date() })
        .where(
          and(
            eq(authSessions.userId, session.userId),
            isNull(authSessions.revokedAt),
          ),
        );
      throw new UnauthorizedException(
        'Refresh token sudah digunakan sebelumnya. Silakan login ulang.',
      );
    }

    if (session.expiresAt.getTime() <= Date.now()) {
      throw new UnauthorizedException('Refresh token telah kedaluwarsa.');
    }

    const [user] = await db
      .select({
        id: users.id,
        email: users.email,
        name: users.name,
        createdAt: users.createdAt,
      })
      .from(users)
      .where(eq(users.id, claims.sub))
      .limit(1);

    if (!user) {
      throw new UnauthorizedException('Pengguna tidak ditemukan.');
    }

    const nextPair = this.createTokenPair(user);
    const nextTokenHash = this.hashToken(nextPair.refreshToken);
    const nextExpiresAt = new Date(Date.now() + REFRESH_TOKEN_TTL_SEC * 1000);

    await db.transaction(async (tx) => {
      const [newSession] = await tx
        .insert(authSessions)
        .values({
          userId: user.id,
          tokenHash: nextTokenHash,
          expiresAt: nextExpiresAt,
        })
        .returning({ id: authSessions.id });

      await tx
        .update(authSessions)
        .set({
          revokedAt: new Date(),
          replacedBySessionId: newSession.id,
        })
        .where(eq(authSessions.id, session.id));
    });

    return {
      ...nextPair,
      user,
    };
  }

  async logout(refreshToken: string): Promise<{ revoked: boolean }> {
    const tokenHash = this.hashToken(refreshToken);
    const db = this.databaseService.db;

    const updated = await db
      .update(authSessions)
      .set({ revokedAt: new Date() })
      .where(and(eq(authSessions.tokenHash, tokenHash), isNull(authSessions.revokedAt)))
      .returning({ id: authSessions.id });

    return { revoked: updated.length > 0 };
  }

  verifyAccessToken(token: string): AuthenticatedUser {
    const claims = this.verifyJwt(token, 'access');
    return {
      userId: claims.sub,
      email: claims.email,
    };
  }

  async getProfile(userId: string): Promise<AuthUserSummary> {
    const db = this.databaseService.db;
    const [user] = await db
      .select({
        id: users.id,
        email: users.email,
        name: users.name,
        createdAt: users.createdAt,
      })
      .from(users)
      .where(eq(users.id, userId))
      .limit(1);

    if (!user) {
      throw new NotFoundException('Pengguna tidak ditemukan.');
    }

    return user;
  }

  private async issueSessionTokens(
    user: AuthUserSummary,
  ): Promise<AuthTokenResponse> {
    const pair = this.createTokenPair(user);
    const db = this.databaseService.db;

    await db.insert(authSessions).values({
      userId: user.id,
      tokenHash: this.hashToken(pair.refreshToken),
      expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_SEC * 1000),
    });

    return {
      ...pair,
      user,
    };
  }

  private createTokenPair(user: AuthUserSummary): {
    accessToken: string;
    refreshToken: string;
    tokenType: 'Bearer';
    expiresInSec: number;
  } {
    const accessSecret = this.getJwtSecret('JWT_ACCESS_SECRET');
    const refreshSecret = this.getJwtSecret('JWT_REFRESH_SECRET');

    const accessToken = jwt.sign(
      { sub: user.id, email: user.email, type: 'access' } satisfies JwtPayloadClaims,
      accessSecret,
      { expiresIn: ACCESS_TOKEN_TTL_SEC },
    );

    const refreshToken = jwt.sign(
      {
        sub: user.id,
        email: user.email,
        type: 'refresh',
        jti: randomUUID(),
      } satisfies JwtPayloadClaims,
      refreshSecret,
      { expiresIn: REFRESH_TOKEN_TTL_SEC },
    );

    return {
      accessToken,
      refreshToken,
      tokenType: 'Bearer',
      expiresInSec: ACCESS_TOKEN_TTL_SEC,
    };
  }

  private verifyJwt(
    token: string,
    expectedType: 'access' | 'refresh',
  ): JwtPayloadClaims {
    const secret =
      expectedType === 'access'
        ? this.getJwtSecret('JWT_ACCESS_SECRET')
        : this.getJwtSecret('JWT_REFRESH_SECRET');

    try {
      const decoded = jwt.verify(token, secret) as Partial<JwtPayloadClaims>;
      if (
        !decoded ||
        typeof decoded.sub !== 'string' ||
        typeof decoded.email !== 'string' ||
        decoded.type !== expectedType
      ) {
        throw new UnauthorizedException('Token tidak valid.');
      }
      return decoded as JwtPayloadClaims;
    } catch (error) {
      if (error instanceof UnauthorizedException) {
        throw error;
      }
      throw new UnauthorizedException('Token tidak valid atau kedaluwarsa.');
    }
  }

  private getJwtSecret(
    key: 'JWT_ACCESS_SECRET' | 'JWT_REFRESH_SECRET',
  ): string {
    const value = this.configService.get<string>(key)?.trim();
    if (!value || value.length < 16) {
      throw new Error(`${key} is not configured or too short.`);
    }
    return value;
  }

  private hashToken(token: string): string {
    return createHash('sha256').update(token).digest('hex');
  }
}
