import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Inject,
  Post,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiBody,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { parseWithZod } from '../../common/validation/zod.util';
import {
  AuthenticatedUser,
  AuthService,
  AuthTokenResponse,
  AuthUserSummary,
} from './auth.service';
import { CurrentUser } from './decorators/current-user.decorator';
import {
  GoogleAuthDto,
  LoginDto,
  LogoutDto,
  RefreshTokenDto,
  RegisterDto,
  googleAuthSchema,
  loginSchema,
  logoutSchema,
  refreshTokenSchema,
  registerSchema,
} from './dto/auth.dto';
import { JwtAuthGuard } from './guards/jwt-auth.guard';

@ApiTags('auth')
@Controller('auth')
export class AuthController {
  constructor(@Inject(AuthService) private readonly authService: AuthService) {}

  @Post('register')
  @ApiOperation({ summary: 'Daftar akun baru dengan Email & Password' })
  @ApiBody({ type: RegisterDto })
  @ApiOkResponse({ description: 'Registrasi berhasil dan mengembalikan token JWT' })
  async register(@Body() body: RegisterDto): Promise<AuthTokenResponse> {
    const dto = parseWithZod(registerSchema, body);
    return this.authService.register(dto);
  }

  @Post('login')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Masuk dengan Email & Password' })
  @ApiBody({ type: LoginDto })
  @ApiOkResponse({ description: 'Login berhasil dan mengembalikan token JWT' })
  async login(@Body() body: LoginDto): Promise<AuthTokenResponse> {
    const dto = parseWithZod(loginSchema, body);
    return this.authService.login(dto);
  }

  @Post('google')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Masuk atau daftar menggunakan Google Sign-In ID Token' })
  @ApiBody({ type: GoogleAuthDto })
  @ApiOkResponse({ description: 'Autentikasi Google berhasil' })
  async googleSignIn(@Body() body: GoogleAuthDto): Promise<AuthTokenResponse> {
    const dto = parseWithZod(googleAuthSchema, body);
    return this.authService.googleSignIn(dto);
  }

  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Rotasi Refresh Token untuk memperoleh Access Token baru' })
  @ApiBody({ type: RefreshTokenDto })
  @ApiOkResponse({ description: 'Token berhasil dirotasi' })
  async refresh(@Body() body: RefreshTokenDto): Promise<AuthTokenResponse> {
    const dto = parseWithZod(refreshTokenSchema, body);
    return this.authService.refresh(dto.refreshToken);
  }

  @Post('logout')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Revokasi Refresh Token aktif saat logout' })
  @ApiBody({ type: LogoutDto })
  @ApiOkResponse({ description: 'Logout berhasil' })
  async logout(@Body() body: LogoutDto): Promise<{ revoked: boolean }> {
    const dto = parseWithZod(logoutSchema, body);
    return this.authService.logout(dto.refreshToken);
  }

  @Get('me')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Ambil profil pengguna yang sedang login' })
  @ApiOkResponse({ description: 'Profil pengguna terautentikasi' })
  async getMe(@CurrentUser() user: AuthenticatedUser): Promise<AuthUserSummary> {
    return this.authService.getProfile(user.userId);
  }
}
