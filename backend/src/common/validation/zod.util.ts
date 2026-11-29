import { BadRequestException } from '@nestjs/common';
import { ZodType } from 'zod';

/**
 * Memvalidasi payload menggunakan skema Zod dan melempar BadRequestException
 * dengan rincian field yang terstruktur bila validasi gagal.
 */
export function parseWithZod<T>(schema: ZodType<T>, payload: unknown): T {
  const result = schema.safeParse(payload);
  if (!result.success) {
    throw new BadRequestException({
      message: 'Validasi input gagal',
      errors: result.error.issues.map((issue) => ({
        path: issue.path.join('.'),
        message: issue.message,
      })),
    });
  }
  return result.data;
}
