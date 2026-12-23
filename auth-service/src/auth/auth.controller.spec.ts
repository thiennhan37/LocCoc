import { UnauthorizedException } from '@nestjs/common';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AuthController } from './auth.controller.js';
import type { AuthService } from './auth.service.js';

function controller(auth: Record<string, ReturnType<typeof vi.fn>>) {
  return new AuthController(auth as unknown as AuthService);
}

function response() {
  return {
    cookie: vi.fn(),
    clearCookie: vi.fn(),
  };
}

describe('AuthController dashboard refresh cookie', () => {
  afterEach(() => vi.unstubAllEnvs());

  it('sets an HttpOnly cookie and omits the refresh token for the dashboard login', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'http://localhost:3001');
    const auth = {
      login: vi.fn().mockResolvedValue({
        authenticated: true,
        user: { id: 'admin-1', email: 'admin@example.com', role: 'admin' },
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
        expiresIn: 900,
        refreshExpiresIn: 3600,
      }),
    };
    const res = response();

    const result = await controller(auth).login(
      { email: 'admin@example.com', password: 'secret' },
      '127.0.0.1',
      'test-browser',
      'web',
      'http://localhost:3001',
      res,
    );

    expect(auth.login).toHaveBeenCalledWith(
      { email: 'admin@example.com', password: 'secret' },
      expect.objectContaining({ adminDashboard: true }),
    );
    expect(res.cookie).toHaveBeenCalledWith(
      'loccoc_admin_refresh',
      'refresh-token',
      expect.objectContaining({
        httpOnly: true,
        secure: false,
        sameSite: 'lax',
        path: '/',
        maxAge: 3_600_000,
      }),
    );
    expect(result).not.toHaveProperty('refreshToken');
    expect(result).toHaveProperty('accessToken', 'access-token');
  });

  it('keeps the existing JSON refresh-token contract for other clients', async () => {
    const auth = {
      login: vi.fn().mockResolvedValue({
        authenticated: true,
        user: { id: 'user-1', email: 'user@example.com', role: 'user' },
        accessToken: 'access-token',
        refreshToken: 'mobile-refresh-token',
      }),
      refresh: vi.fn().mockResolvedValue({
        accessToken: 'next-access-token',
        refreshToken: 'next-mobile-refresh-token',
        tokenType: 'Bearer',
        expiresIn: 900,
        refreshExpiresIn: 3600,
      }),
    };
    const res = response();
    const authController = controller(auth);

    const login = await authController.login(
      { email: 'user@example.com', password: 'secret' },
      '127.0.0.1',
      'mobile-sdk',
      'ios',
      undefined,
      res,
    );
    const refresh = await authController.refresh(
      { refreshToken: 'mobile-refresh-token' },
      '127.0.0.1',
      'mobile-sdk',
      'ios',
      undefined,
      undefined,
      res,
    );

    expect(login).toHaveProperty('refreshToken', 'mobile-refresh-token');
    expect(refresh).toHaveProperty('refreshToken', 'next-mobile-refresh-token');
    expect(refresh).not.toHaveProperty('user');
    expect(res.cookie).not.toHaveBeenCalled();
    expect(auth.refresh).toHaveBeenCalledWith(
      { refreshToken: 'mobile-refresh-token' },
      expect.objectContaining({ adminDashboard: false }),
    );
  });

  it('rotates a cookie refresh token without returning it to dashboard JavaScript', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'http://localhost:3001');
    const auth = {
      refresh: vi.fn().mockResolvedValue({
        accessToken: 'next-access-token',
        refreshToken: 'rotated-refresh-token',
        tokenType: 'Bearer',
        expiresIn: 900,
        refreshExpiresIn: 3600,
        user: { id: 'admin-1', email: 'admin@example.com', role: 'admin' },
      }),
    };
    const res = response();

    const result = await controller(auth).refresh(
      {},
      '127.0.0.1',
      'test-browser',
      'web',
      'http://localhost:3001',
      'loccoc_admin_refresh=old-refresh-token',
      res,
    );

    expect(auth.refresh).toHaveBeenCalledWith(
      { refreshToken: 'old-refresh-token' },
      expect.objectContaining({ adminDashboard: true }),
    );
    expect(res.cookie).toHaveBeenCalledWith(
      'loccoc_admin_refresh',
      'rotated-refresh-token',
      expect.objectContaining({ httpOnly: true, sameSite: 'lax', path: '/' }),
    );
    expect(result).not.toHaveProperty('refreshToken');
    expect(result).toHaveProperty('user.email', 'admin@example.com');
  });

  it('treats a dashboard refresh without a cookie as an expired session', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'http://localhost:3001');
    const auth = { refresh: vi.fn() };

    await expect(controller(auth).refresh(
      {},
      '127.0.0.1',
      undefined,
      undefined,
      'http://localhost:3001',
      undefined,
      response(),
    )).rejects.toBeInstanceOf(UnauthorizedException);
    expect(auth.refresh).not.toHaveBeenCalled();
  });

  it('ignores the dashboard cookie for other origins and keeps the JSON refresh/logout flow', async () => {
    const auth = {
      refresh: vi.fn().mockResolvedValue({
        accessToken: 'next-access-token',
        refreshToken: 'next-mobile-refresh-token',
        tokenType: 'Bearer',
        expiresIn: 900,
        refreshExpiresIn: 3600,
      }),
      logout: vi.fn().mockResolvedValue({ revoked: true }),
    };
    const authController = controller(auth);
    const res = response();

    const refreshed = await authController.refresh(
      { refreshToken: 'mobile-refresh-token' },
      '127.0.0.1',
      undefined,
      undefined,
      'https://attacker.example',
      'loccoc_admin_refresh=refresh-token',
      res,
    );
    expect(refreshed).toHaveProperty('refreshToken', 'next-mobile-refresh-token');
    expect(auth.refresh).toHaveBeenCalledWith(
      { refreshToken: 'mobile-refresh-token' },
      expect.objectContaining({ adminDashboard: false }),
    );

    await authController.logout(
      {
        userId: 'admin-1',
        sessionId: 'session-1',
        role: 'admin',
        roles: ['admin'],
        scopes: [],
        issuer: 'loccoc-auth',
        audience: 'loccoc-api',
      },
      'https://attacker.example',
      res,
    );
    expect(auth.logout).toHaveBeenCalledWith({ userId: 'admin-1', sessionId: 'session-1' });
    expect(res.clearCookie).not.toHaveBeenCalled();
    expect(res.cookie).not.toHaveBeenCalled();
  });

  it('ignores malformed dashboard origins without breaking non-dashboard login', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'not-an-origin,https://admin.example/path');
    const auth = {
      login: vi.fn().mockResolvedValue({
        authenticated: true,
        user: { id: 'user-1', email: 'user@example.com', role: 'user' },
        accessToken: 'access-token',
        refreshToken: 'mobile-refresh-token',
      }),
    };
    const res = response();

    const result = await controller(auth).login(
      { email: 'user@example.com', password: 'secret' },
      '127.0.0.1',
      'mobile-sdk',
      'ios',
      undefined,
      res,
    );

    expect(result).toHaveProperty('refreshToken', 'mobile-refresh-token');
    expect(auth.login).toHaveBeenCalledWith(
      { email: 'user@example.com', password: 'secret' },
      expect.objectContaining({ adminDashboard: false }),
    );
    expect(res.cookie).not.toHaveBeenCalled();
  });

  it('clears the dashboard refresh cookie after logout', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'http://localhost:3001');
    const auth = { logout: vi.fn().mockResolvedValue({ revoked: true }) };
    const res = response();

    await controller(auth).logout(
      {
        userId: 'admin-1',
        sessionId: 'session-1',
        role: 'admin',
        roles: ['admin'],
        scopes: [],
        issuer: 'loccoc-auth',
        audience: 'loccoc-api',
      },
      'http://localhost:3001',
      res,
    );

    expect(auth.logout).toHaveBeenCalledWith({ userId: 'admin-1', sessionId: 'session-1' });
    expect(res.clearCookie).toHaveBeenCalledWith(
      'loccoc_admin_refresh',
      expect.objectContaining({ httpOnly: true, sameSite: 'lax', path: '/' }),
    );
  });

  it('rotates the dashboard refresh cookie after a password change', async () => {
    vi.stubEnv('ADMIN_DASHBOARD_ORIGINS', 'http://localhost:3001');
    const auth = {
      changePassword: vi.fn().mockResolvedValue({
        message: 'Password changed',
        accessToken: 'new-access-token',
        refreshToken: 'new-refresh-token',
        expiresIn: 900,
        refreshExpiresIn: 3600,
      }),
    };
    const res = response();
    const result = await controller(auth).changePassword(
      { currentPassword: 'old-password', newPassword: 'new-password-2026' },
      {
        userId: 'admin-1',
        sessionId: 'old-session',
        role: 'admin',
        roles: ['admin'],
        scopes: [],
        issuer: 'loccoc-auth',
        audience: 'loccoc-api',
      },
      '127.0.0.1',
      'test-browser',
      'web',
      'http://localhost:3001',
      res,
    );

    expect(res.cookie).toHaveBeenCalledWith(
      'loccoc_admin_refresh',
      'new-refresh-token',
      expect.objectContaining({ httpOnly: true, sameSite: 'lax', path: '/' }),
    );
    expect(result).not.toHaveProperty('refreshToken');
    expect(result).toHaveProperty('accessToken', 'new-access-token');
  });
});
