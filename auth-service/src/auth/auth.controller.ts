import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  Get,
  Header,
  Headers,
  HttpCode,
  HttpStatus,
  Ip,
  Logger,
  Post,
  Res,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { CurrentUser, Public, RateLimit, Roles, type AuthenticatedUser } from '@loccoc/common';
import { AuthService, type AuthRequestContext } from './auth.service.js';
import { ChangePasswordDto } from './dto/change-password.dto.js';
import { ForgotPasswordDto, ResetPasswordDto } from './dto/password-reset.dto.js';
import { LoginDto } from './dto/login.dto.js';
import { RefreshDto } from './dto/refresh.dto.js';
import { RegisterDto } from './dto/register.dto.js';
import { ResendOtpDto, VerifyOtpDto } from './dto/otp.dto.js';

const ADMIN_REFRESH_COOKIE = 'loccoc_admin_refresh';
const DEFAULT_ADMIN_DASHBOARD_ORIGIN = 'http://localhost:3001';

type RefreshCookieOptions = {
  httpOnly: true;
  secure: boolean;
  sameSite: 'lax';
  path: '/';
  maxAge?: number;
};

type CookieResponse = {
  cookie(name: string, value: string, options: RefreshCookieOptions): void;
  clearCookie(name: string, options: RefreshCookieOptions): void;
};

@Controller('auth')
export class AuthController {
  private readonly logger = new Logger(AuthController.name);
  private readonly warnedInvalidOrigins = new Set<string>();

  constructor(private readonly auth: AuthService) {}

  @Get('me')
  @Header('Cache-Control', 'no-store')
  @Roles('user', 'moderator', 'admin')
  @RateLimit(60, 60_000)
  me(@CurrentUser() user: AuthenticatedUser): { userId: string; role: string } {
    return { userId: user.userId, role: user.role };
  }

  @Post('register')
  @Public()
  @RateLimit(5, 60_000)
  register(@Body() dto: RegisterDto, @Ip() ip: string) { return this.auth.register(dto, { ip }); }

  @Post('verify-otp')
  @Public()
  @HttpCode(HttpStatus.OK)
  @RateLimit(10, 60_000)
  verifyOtp(@Body() dto: VerifyOtpDto) { return this.auth.verifyOtp(dto); }

  @Post('resend-otp')
  @Public()
  @HttpCode(HttpStatus.OK)
  @RateLimit(5, 60_000)
  resendOtp(@Body() dto: ResendOtpDto, @Ip() ip: string) { return this.auth.resendOtp(dto, { ip }); }

  @Post('login')
  @Public()
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @RateLimit(10, 60_000)
  async login(
    @Body() dto: LoginDto,
    @Ip() ip: string,
    @Headers('user-agent') userAgent: string | undefined,
    @Headers('x-platform') platform: string | undefined,
    @Headers('origin') origin: string | undefined,
    @Res({ passthrough: true }) response: CookieResponse,
  ) {
    const adminDashboard = this.isAdminDashboardOrigin(origin);
    const result = await this.auth.login(dto, { ip, userAgent, platform, adminDashboard });
    if (!adminDashboard) return result;

    const refreshToken = result.refreshToken;
    if (typeof refreshToken !== 'string' || typeof result.accessToken !== 'string') {
      throw new ServiceUnavailableException('Authentication session could not be created');
    }

    response.cookie(ADMIN_REFRESH_COOKIE, refreshToken, this.cookieOptions(result.refreshExpiresIn));
    return this.withoutRefreshToken({ ...result, refreshToken });
  }

  @Post('refresh')
  @Public()
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @RateLimit(20, 60_000)
  async refresh(
    @Body() dto: RefreshDto,
    @Ip() ip: string,
    @Headers('user-agent') userAgent: string | undefined,
    @Headers('x-platform') platform: string | undefined,
    @Headers('origin') origin: string | undefined,
    @Headers('cookie') cookieHeader: string | undefined,
    @Res({ passthrough: true }) response: CookieResponse,
  ) {
    const refreshCookie = this.readCookie(cookieHeader, ADMIN_REFRESH_COOKIE);
    const adminDashboard = this.isAdminDashboardOrigin(origin);
    const refreshToken = adminDashboard ? refreshCookie : dto?.refreshToken;
    if (adminDashboard && !refreshToken) {
      throw new UnauthorizedException('Invalid refresh token');
    }
    if (!refreshToken) throw new BadRequestException('Refresh token is required');

    let result: Awaited<ReturnType<AuthService['refresh']>>;
    try {
      result = await this.auth.refresh(
        { refreshToken },
        { ip, userAgent, platform, adminDashboard },
      );
    } catch (error) {
      if (
        adminDashboard &&
        (error instanceof UnauthorizedException || error instanceof ForbiddenException)
      ) {
        response.clearCookie(ADMIN_REFRESH_COOKIE, this.cookieOptions());
      }
      throw error;
    }
    if (!adminDashboard) return result;

    response.cookie(
      ADMIN_REFRESH_COOKIE,
      result.refreshToken,
      this.cookieOptions(result.refreshExpiresIn),
    );
    return this.withoutRefreshToken(result);
  }

  @Post('logout')
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @Roles('user', 'moderator', 'admin')
  async logout(
    @CurrentUser() user: AuthenticatedUser,
    @Headers('origin') origin: string | undefined,
    @Res({ passthrough: true }) response: CookieResponse,
  ) {
    const adminDashboard = this.isAdminDashboardOrigin(origin);
    const result = await this.auth.logout({ userId: user.userId, sessionId: user.sessionId });
    if (adminDashboard) {
      response.clearCookie(ADMIN_REFRESH_COOKIE, this.cookieOptions());
    }
    return result;
  }

  @Post('logout-all')
  @HttpCode(HttpStatus.OK)
  @Roles('user', 'moderator', 'admin')
  logoutAll(@CurrentUser() user: AuthenticatedUser) { return this.auth.logoutAll(user.userId); }

  @Post('change-password')
  @HttpCode(HttpStatus.OK)
  @Roles('user', 'moderator', 'admin')
  async changePassword(
    @Body() dto: ChangePasswordDto,
    @CurrentUser() user: AuthenticatedUser,
    @Ip() ip: string,
    @Headers('user-agent') userAgent?: string,
    @Headers('x-platform') platform?: string,
    @Headers('origin') origin?: string,
    @Res({ passthrough: true }) response?: CookieResponse,
  ) {
    const context: AuthRequestContext = { ip, userAgent, platform };
    const result = await this.auth.changePassword(
      dto,
      { userId: user.userId, sessionId: user.sessionId },
      context,
    );
    if (!this.isAdminDashboardOrigin(origin)) return result;

    const refreshToken = result.refreshToken;
    if (typeof refreshToken !== 'string' || typeof result.accessToken !== 'string' || !response) {
      throw new ServiceUnavailableException('Authentication session could not be created');
    }
    response.cookie(ADMIN_REFRESH_COOKIE, refreshToken, this.cookieOptions(result.refreshExpiresIn));
    return this.withoutRefreshToken({ ...result, refreshToken });
  }

  @Post('forgot-password')
  @Public()
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @RateLimit(5, 60_000)
  requestPasswordReset(@Body() dto: ForgotPasswordDto, @Ip() ip: string) {
    return this.auth.requestPasswordReset(dto, { ip });
  }

  @Post('reset-password')
  @Public()
  @HttpCode(HttpStatus.OK)
  @Header('Cache-Control', 'no-store')
  @RateLimit(5, 60_000)
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.auth.resetPassword(dto);
  }

  private isAdminDashboardOrigin(origin: string | undefined): boolean {
    if (!origin || origin === 'null') return false;
    const configuredOrigins = process.env.ADMIN_DASHBOARD_ORIGINS
      ?.split(',')
      .map((value) => value.trim())
      .filter(Boolean) ?? [DEFAULT_ADMIN_DASHBOARD_ORIGIN];
    for (const configuredOrigin of configuredOrigins) {
      let parsed: URL;
      try {
        parsed = new URL(configuredOrigin);
      } catch {
        this.warnInvalidDashboardOrigin(configuredOrigin);
        continue;
      }
      if (
        (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') ||
        parsed.origin !== configuredOrigin
      ) {
        this.warnInvalidDashboardOrigin(configuredOrigin);
        continue;
      }
      if (parsed.origin === origin) return true;
    }
    return false;
  }

  private warnInvalidDashboardOrigin(configuredOrigin: string): void {
    if (this.warnedInvalidOrigins.has(configuredOrigin)) return;
    this.warnedInvalidOrigins.add(configuredOrigin);
    this.logger.warn('Ignoring an invalid entry in ADMIN_DASHBOARD_ORIGINS');
  }

  private readCookie(header: string | undefined, name: string): string | undefined {
    for (const part of header?.split(';') ?? []) {
      const separator = part.indexOf('=');
      if (separator < 0 || part.slice(0, separator).trim() !== name) continue;
      return part.slice(separator + 1).trim() || undefined;
    }
    return undefined;
  }

  private cookieOptions(maxAgeSeconds?: unknown): RefreshCookieOptions {
    const maxAge =
      typeof maxAgeSeconds === 'number' && Number.isFinite(maxAgeSeconds) && maxAgeSeconds > 0
        ? maxAgeSeconds * 1000
        : undefined;
    return {
      httpOnly: true,
      secure: process.env.NODE_ENV === 'production',
      sameSite: 'lax',
      path: '/',
      ...(maxAge === undefined ? {} : { maxAge }),
    };
  }

  private withoutRefreshToken<T extends { refreshToken: unknown }>(value: T): Omit<T, 'refreshToken'> {
    const { refreshToken: _refreshToken, ...safeValue } = value;
    return safeValue;
  }
}
