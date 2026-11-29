import { randomUUID } from 'node:crypto';
import {
  ConflictException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { describe, expect, it } from 'vitest';
import { DatabaseService } from '../../database/database.service';
import {
  authSessions,
  userTrainingSettings,
  users,
} from '../../database/schema';
import { AuthService } from './auth.service';

interface UserRow {
  id: string;
  email: string;
  passwordHash: string | null;
  googleSub: string | null;
  name: string;
  createdAt: Date;
  updatedAt: Date;
}

interface SessionRow {
  id: string;
  userId: string;
  tokenHash: string;
  expiresAt: Date;
  revokedAt: Date | null;
  replacedBySessionId: string | null;
  createdAt: Date;
}

function createInMemoryAuthDb() {
  const userRows: UserRow[] = [];
  const settingRows: Array<{ userId: string; zoneModel: string; theme: string }> =
    [];
  const sessionRows: SessionRow[] = [];

  const makeSelectChain = (table: unknown) => {
    let whereFn: ((row: Record<string, unknown>) => boolean) | null = null;
    const chain = {
      from: (t: unknown) => makeSelectChain(t),
      where: (expr: unknown) => {
        whereFn = extractPredicate(expr);
        return chain;
      },
      limit: (n: number) => {
        const rows = getRows(table).filter((r) => (whereFn ? whereFn(r) : true));
        return Promise.resolve(rows.slice(0, n));
      },
    };
    return chain;
  };

  function getRows(table: unknown): Array<Record<string, unknown>> {
    if (table === users) {
      return userRows as unknown as Array<Record<string, unknown>>;
    }
    if (table === authSessions) {
      return sessionRows as unknown as Array<Record<string, unknown>>;
    }
    return settingRows as unknown as Array<Record<string, unknown>>;
  }

  function extractPredicate(
    expr: unknown,
  ): (row: Record<string, unknown>) => boolean {
    const strValues: string[] = [];
    let requiresRevokedAtNull = false;
    const visited = new Set<unknown>();

    const visit = (node: unknown) => {
      if (!node || typeof node !== 'object' || visited.has(node)) {
        return;
      }
      visited.add(node);

      if ('value' in node) {
        const val = (node as { value: unknown }).value;
        if (typeof val === 'string') {
          strValues.push(val);
        } else if (Array.isArray(val)) {
          for (const part of val) {
            if (typeof part === 'string' && part.toLowerCase().includes('is null')) {
              requiresRevokedAtNull = true;
            }
          }
        }
      }
      if (
        'queryChunks' in node &&
        Array.isArray((node as { queryChunks: unknown[] }).queryChunks)
      ) {
        for (const c of (node as { queryChunks: unknown[] }).queryChunks) {
          visit(c);
        }
      }
    };
    visit(expr);

    return (row) =>
      strValues.every(
        (val) =>
          row.email === val ||
          row.id === val ||
          row.tokenHash === val ||
          row.userId === val ||
          row.googleSub === val,
      ) && (requiresRevokedAtNull ? row.revokedAt === null : true);
  }

  const dbApi = {
    select: () => makeSelectChain(null),
    insert: (table: unknown) => ({
      values: (vals: Record<string, unknown>) => {
        const executeInsert = () => {
          const now = new Date();
          if (table === users) {
            const row: UserRow = {
              id: randomUUID(),
              email: vals.email as string,
              passwordHash: (vals.passwordHash as string) ?? null,
              googleSub: (vals.googleSub as string) ?? null,
              name: vals.name as string,
              createdAt: now,
              updatedAt: now,
            };
            userRows.push(row);
            return [row];
          }
          if (table === userTrainingSettings) {
            const row = {
              userId: vals.userId as string,
              zoneModel: (vals.zoneModel as string) ?? 'threshold_pace',
              theme: (vals.theme as string) ?? 'dark',
            };
            settingRows.push(row);
            return [row];
          }
          if (table === authSessions) {
            const row: SessionRow = {
              id: randomUUID(),
              userId: vals.userId as string,
              tokenHash: vals.tokenHash as string,
              expiresAt: vals.expiresAt as Date,
              revokedAt: null,
              replacedBySessionId: null,
              createdAt: now,
            };
            sessionRows.push(row);
            return [row];
          }
          return [vals];
        };

        const inserted = executeInsert();
        return {
          returning: () => Promise.resolve(inserted),
          then: (resolve: (v: unknown) => void) => resolve(inserted),
        };
      },
    }),
    update: (table: unknown) => ({
      set: (patch: Record<string, unknown>) => ({
        where: (expr: unknown) => {
          const pred = extractPredicate(expr);
          const matched = getRows(table).filter(pred);
          for (const row of matched) {
            Object.assign(row, patch);
          }
          return {
            returning: () => Promise.resolve(matched),
            then: (resolve: (v: unknown) => void) => resolve(matched),
          };
        },
      }),
    }),
    transaction: async <T>(fn: (tx: unknown) => Promise<T>) => fn(dbApi),
  };

  return {
    dbService: { db: dbApi } as unknown as DatabaseService,
    userRows,
    settingRows,
    sessionRows,
  };
}

describe('AuthService', () => {
  const configService = new ConfigService({
    JWT_ACCESS_SECRET: 'test-access-secret-minimum-32-chars-long',
    JWT_REFRESH_SECRET: 'test-refresh-secret-minimum-32-chars-long',
  });

  it('registers, logs in, rotates refresh token, detects reuse, and logs out', async () => {
    const { dbService, settingRows, sessionRows } = createInMemoryAuthDb();
    const authService = new AuthService(dbService, configService);

    const registered = await authService.register({
      email: 'Runner@Example.com',
      password: 'Password123!',
      name: 'Gallang',
    });

    expect(registered.user.email).toBe('runner@example.com');
    expect(registered.tokenType).toBe('Bearer');
    expect(settingRows).toHaveLength(1);
    expect(sessionRows).toHaveLength(1);

    const verified = authService.verifyAccessToken(registered.accessToken);
    expect(verified.userId).toBe(registered.user.id);
    expect(verified.email).toBe('runner@example.com');

    await expect(
      authService.register({
        email: 'runner@example.com',
        password: 'Password123!',
        name: 'Duplicate',
      }),
    ).rejects.toBeInstanceOf(ConflictException);

    const loggedIn = await authService.login({
      email: 'runner@example.com',
      password: 'Password123!',
    });
    expect(loggedIn.accessToken).toBeTruthy();

    await expect(
      authService.login({
        email: 'runner@example.com',
        password: 'WrongPassword!',
      }),
    ).rejects.toBeInstanceOf(UnauthorizedException);

    const rotated = await authService.refresh(registered.refreshToken);
    expect(rotated.refreshToken).not.toBe(registered.refreshToken);
    expect(sessionRows[0].revokedAt).not.toBeNull();
    expect(sessionRows[0].replacedBySessionId).toBeTruthy();

    // Reuse of already-rotated token revokes all active sessions for the user
    await expect(
      authService.refresh(registered.refreshToken),
    ).rejects.toBeInstanceOf(UnauthorizedException);
    expect(sessionRows.every((s) => s.revokedAt !== null)).toBe(true);

    const freshLogin = await authService.login({
      email: 'runner@example.com',
      password: 'Password123!',
    });
    const logoutRes = await authService.logout(freshLogin.refreshToken);
    expect(logoutRes.revoked).toBe(true);
  });

  it('throws ServiceUnavailableException for Google Sign-In when GOOGLE_CLIENT_ID is missing', async () => {
    const { dbService } = createInMemoryAuthDb();
    const authService = new AuthService(dbService, configService);

    await expect(
      authService.googleSignIn({ idToken: 'fake-google-token' }),
    ).rejects.toBeInstanceOf(ServiceUnavailableException);
  });
});
