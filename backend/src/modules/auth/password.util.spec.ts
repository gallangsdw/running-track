import { describe, expect, it } from 'vitest';
import { hashPassword, verifyPassword } from './password.util';

describe('password.util', () => {
  it('hashes and verifies matching password with random salt', async () => {
    const hash1 = await hashPassword('StrongPass123!');
    const hash2 = await hashPassword('StrongPass123!');

    expect(hash1).not.toBe(hash2);
    expect(hash1.split(':')).toHaveLength(2);
    await expect(verifyPassword('StrongPass123!', hash1)).resolves.toBe(true);
    await expect(verifyPassword('WrongPass123!', hash1)).resolves.toBe(false);
  });

  it('returns false for malformed stored hash', async () => {
    await expect(verifyPassword('StrongPass123!', 'not-a-hash')).resolves.toBe(
      false,
    );
    await expect(verifyPassword('StrongPass123!', 'abcd:ef01')).resolves.toBe(
      false,
    );
  });
});
