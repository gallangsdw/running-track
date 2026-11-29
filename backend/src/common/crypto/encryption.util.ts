import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';

const ALGORITHM = 'aes-256-gcm';
const IV_BYTES = 12;
const KEY_BYTES = 32;

function parseHexKey(hexKey: string): Buffer {
  const normalized = hexKey.trim();
  if (!/^[0-9a-fA-F]{64}$/.test(normalized)) {
    throw new Error(
      'Encryption key must be a 64-character hexadecimal string (32 bytes).',
    );
  }
  return Buffer.from(normalized, 'hex');
}

/**
 * Mengenkripsi kredensial sensitif (mis. API Key / OAuth token Intervals.icu)
 * menggunakan AES-256-GCM dengan IV acak per operasi. Format: iv:authTag:ciphertext (hex).
 */
export function encryptSecret(plaintext: string, hexKey: string): string {
  const key = parseHexKey(hexKey);
  if (key.length !== KEY_BYTES) {
    throw new Error('Invalid AES-256-GCM key length.');
  }

  const iv = randomBytes(IV_BYTES);
  const cipher = createCipheriv(ALGORITHM, key, iv);
  const encrypted = Buffer.concat([
    cipher.update(plaintext, 'utf8'),
    cipher.final(),
  ]);
  const authTag = cipher.getAuthTag();

  return `${iv.toString('hex')}:${authTag.toString('hex')}:${encrypted.toString('hex')}`;
}

/**
 * Mendekripsi payload AES-256-GCM berformat iv:authTag:ciphertext (hex).
 */
export function decryptSecret(payload: string, hexKey: string): string {
  const key = parseHexKey(hexKey);
  const parts = payload.split(':');
  if (parts.length !== 3) {
    throw new Error('Malformed encrypted secret payload.');
  }

  const [ivHex, authTagHex, cipherHex] = parts;
  const iv = Buffer.from(ivHex, 'hex');
  const authTag = Buffer.from(authTagHex, 'hex');
  const ciphertext = Buffer.from(cipherHex, 'hex');

  if (iv.length !== IV_BYTES || authTag.length !== 16) {
    throw new Error('Invalid IV or authentication tag length.');
  }

  const decipher = createDecipheriv(ALGORITHM, key, iv);
  decipher.setAuthTag(authTag);

  const decrypted = Buffer.concat([
    decipher.update(ciphertext),
    decipher.final(),
  ]);
  return decrypted.toString('utf8');
}
