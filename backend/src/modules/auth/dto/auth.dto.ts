import { ApiProperty } from '@nestjs/swagger';
import { z } from 'zod';

export const registerSchema = z.object({
  email: z.string().trim().email('Format email tidak valid').max(255),
  password: z
    .string()
    .min(8, 'Password minimal 8 karakter')
    .max(128, 'Password maksimal 128 karakter'),
  name: z.string().trim().min(1, 'Nama wajib diisi').max(120),
});

export const loginSchema = z.object({
  email: z.string().trim().email('Format email tidak valid'),
  password: z.string().min(1, 'Password wajib diisi'),
});

export const googleAuthSchema = z.object({
  idToken: z.string().trim().min(1, 'Google ID token wajib diisi'),
});

export const refreshTokenSchema = z.object({
  refreshToken: z.string().trim().min(1, 'Refresh token wajib diisi'),
});

export const logoutSchema = z.object({
  refreshToken: z.string().trim().min(1, 'Refresh token wajib diisi'),
});

export class RegisterDto {
  @ApiProperty({ type: String, example: 'runner@example.com' })
  email!: string;

  @ApiProperty({ type: String, example: 'StrongPass123!', minLength: 8 })
  password!: string;

  @ApiProperty({ type: String, example: 'Gallang Sadewa' })
  name!: string;
}

export class LoginDto {
  @ApiProperty({ type: String, example: 'runner@example.com' })
  email!: string;

  @ApiProperty({ type: String, example: 'StrongPass123!' })
  password!: string;
}

export class GoogleAuthDto {
  @ApiProperty({
    type: String,
    description: 'Google OAuth2 ID token dari klien mobile/web',
  })
  idToken!: string;
}

export class RefreshTokenDto {
  @ApiProperty({
    type: String,
    description: 'Refresh token JWT aktif untuk rotasi sesi',
  })
  refreshToken!: string;
}

export class LogoutDto {
  @ApiProperty({
    type: String,
    description: 'Refresh token JWT yang akan direvokasi',
  })
  refreshToken!: string;
}
