import { BadRequestException } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import type { Redis } from 'ioredis';
import type { DataSource, Repository } from 'typeorm';
import { describe, expect, it, vi } from 'vitest';
import { Account, AccountRole, AccountStatus } from './entities/account.entity.js';
import { RefreshToken } from './entities/refresh-token.entity.js';
import { Session } from './entities/session.entity.js';
import { AuthService } from './auth.service.js';
import type { OtpService } from './services/otp.service.js';
import type { PasswordService } from './services/password.service.js';
import type { TokenService } from './services/token.service.js';

function setup(account: Account | null = createAdmin()) {
  const accounts = {
    findOne: vi.fn().mockResolvedValue(account),
    save: vi.fn(async (value: Account) => value),
  };
  const sessions = {
    find: vi.fn().mockResolvedValue([{ id: 'active-session' }]),
    update: vi.fn().mockResolvedValue({ affected: 1 }),
  };
  const refreshTokens = {
    update: vi.fn().mockResolvedValue({ affected: 1 }),
  };
  const manager = {
    getRepository: (entity: unknown) => {
      if (entity === Account) return accounts;
      if (entity === Session) return sessions;
      return refreshTokens;
    },
  };
  const dataSource = {
    transaction: vi.fn(async (work: (transactionManager: unknown) => Promise<unknown>) => work(manager)),
  };
  const passwords = {
    validatePolicy: vi.fn().mockReturnValue([]),
    hash: vi.fn(async (value: string) => `hashed:${value}`),
  };
  const otps = {
    issue: vi.fn().mockResolvedValue({ expiresIn: 300 }),
    verifyPasswordReset: vi.fn().mockResolvedValue(true),
  };
  const redis = { set: vi.fn().mockResolvedValue('OK') };
  const config = { get: vi.fn().mockReturnValue(900) };
  const service = new AuthService(
    accounts as unknown as Repository<Account>,
    sessions as unknown as Repository<Session>,
    refreshTokens as unknown as Repository<RefreshToken>,
    passwords as unknown as PasswordService,
    otps as unknown as OtpService,
    redis as unknown as Redis,
    config as unknown as ConfigService,
    {} as TokenService,
    dataSource as unknown as DataSource,
  );
  return { service, accounts, sessions, refreshTokens, passwords, otps, redis, dataSource };
}

function createAdmin(): Account {
  return {
    id: 'admin-id',
    email: 'admin@example.com',
    phone: null,
    passwordHash: 'old-hash',
    role: AccountRole.ADMIN,
    status: AccountStatus.ACTIVE,
    emailVerifiedAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
    deletedAt: null,
  };
}

describe('AuthService password reset', () => {
  it('sends a purpose-scoped code without checking whether the email is an admin account', async () => {
    const { service, accounts, otps } = setup();
    const result = await service.requestPasswordReset(
      { email: ' Admin@Example.com ' },
      { ip: '192.0.2.10' },
    );

    expect(result.message).toMatch(/only for an active admin account/i);
    expect(result.requestId).toMatch(/^[0-9a-f-]{36}$/i);
    expect(result.expiresIn).toBe(300);
    expect(otps.issue).toHaveBeenCalledWith(
      'admin@example.com',
      '192.0.2.10',
      'email',
      result.requestId,
      'password_reset',
    );
    expect(accounts.findOne).not.toHaveBeenCalled();
  });

  it('sends the same generic recovery email to addresses without an admin account', async () => {
    const { service, accounts, otps } = setup(null);
    const result = await service.requestPasswordReset({ email: 'unknown@example.com' });

    expect(result.message).toMatch(/only for an active admin account/i);
    expect(otps.issue).toHaveBeenCalledWith(
      'unknown@example.com',
      'unknown',
      'email',
      result.requestId,
      'password_reset',
    );
    expect(accounts.findOne).not.toHaveBeenCalled();
  });

  it('changes the password and revokes every active session after a valid code', async () => {
    const { service, accounts, sessions, refreshTokens, otps, redis } = setup();
    const result = await service.resetPassword({
      email: 'ADMIN@example.com',
      requestId: '4c39f249-05f0-4461-a123-38472dcbf2ba',
      otp: '123456',
      newPassword: 'a-new-admin-password-2026',
    });

    expect(result.message).toMatch(/sign in again/i);
    expect(otps.verifyPasswordReset).toHaveBeenCalledWith(
      'admin@example.com',
      '4c39f249-05f0-4461-a123-38472dcbf2ba',
      '123456',
    );
    expect(accounts.save).toHaveBeenCalledWith(expect.objectContaining({
      passwordHash: 'hashed:a-new-admin-password-2026',
    }));
    expect(sessions.update).toHaveBeenCalledOnce();
    expect(refreshTokens.update).toHaveBeenCalledOnce();
    expect(redis.set).toHaveBeenCalledWith('auth:revoked:sid:active-session', '1', 'EX', 900);
  });

  it('does not open a database transaction for an invalid or expired code', async () => {
    const { service, otps, dataSource } = setup();
    otps.verifyPasswordReset.mockResolvedValue(false);

    await expect(service.resetPassword({
      email: 'admin@example.com',
      requestId: '4c39f249-05f0-4461-a123-38472dcbf2ba',
      otp: '123456',
      newPassword: 'a-new-admin-password-2026',
    })).rejects.toBeInstanceOf(BadRequestException);
    expect(dataSource.transaction).not.toHaveBeenCalled();
  });

  it('does not reset a password for a non-admin account', async () => {
    const account = createAdmin();
    account.role = AccountRole.USER;
    const { service, accounts, passwords } = setup(account);

    await expect(service.resetPassword({
      email: 'admin@example.com',
      requestId: '4c39f249-05f0-4461-a123-38472dcbf2ba',
      otp: '123456',
      newPassword: 'a-new-admin-password-2026',
    })).rejects.toBeInstanceOf(BadRequestException);
    expect(accounts.save).not.toHaveBeenCalled();
    expect(passwords.hash).not.toHaveBeenCalled();
  });
});
