import { describe, expect, it } from 'vitest';
import { decryptSecret, encryptSecret } from './encryption.util';

const TEST_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const OTHER_KEY =
  'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

describe('encryption.util (AES-256-GCM)', () => {
  it('melakukan round-trip enkripsi dan dekripsi dengan benar', () => {
    const secret = 'intervals_api_key_secret_12345';
    const encrypted = encryptSecret(secret, TEST_KEY);
    expect(encrypted.split(':')).toHaveLength(3);
    expect(decryptSecret(encrypted, TEST_KEY)).toBe(secret);
  });

  it('menghasilkan ciphertext berbeda tiap pemanggilan karena IV acak', () => {
    const secret = 'same-token';
    const first = encryptSecret(secret, TEST_KEY);
    const second = encryptSecret(secret, TEST_KEY);
    expect(first).not.toBe(second);
    expect(decryptSecret(first, TEST_KEY)).toBe(secret);
    expect(decryptSecret(second, TEST_KEY)).toBe(secret);
  });

  it('gagal saat didekripsi dengan key yang salah atau authTag diubah', () => {
    const encrypted = encryptSecret('secret-token', TEST_KEY);
    expect(() => decryptSecret(encrypted, OTHER_KEY)).toThrow();

    const [iv, tag, cipher] = encrypted.split(':');
    const tamperedTag = `${tag.slice(0, -2)}00`;
    expect(() =>
      decryptSecret(`${iv}:${tamperedTag}:${cipher}`, TEST_KEY),
    ).toThrow();
  });

  it('menolak key yang bukan 64 karakter hex', () => {
    expect(() => encryptSecret('abc', 'short-key')).toThrow();
  });
});
