import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { AccountSnapshot, AccessDecision } from '@loccoc/common';
import type { ConfigService } from '@nestjs/config';
import type { DataSource, EntityManager } from 'typeorm';
import type { JwtVerifier } from '@loccoc/common';
import { AccountAccessService } from './account-access.service.js';

const ADMIN_ID = '22222222-2222-4222-8222-222222222222';
const TARGET_ID = '11111111-1111-4111-8111-111111111111';

describe('AccountAccessService.setStatus', () => {
  let service: AccountAccessService;
  let query: ReturnType<typeof vi.fn>;
  let transaction: ReturnType<typeof vi.fn>;

  beforeEach(() => {
    query = vi.fn();
    const manager = { query } as unknown as EntityManager;
    transaction = vi.fn(async (work: (manager: EntityManager) => Promise<unknown>) =>
      work(manager),
    );
    service = new AccountAccessService(
      { query, transaction } as unknown as DataSource,
      {} as ConfigService,
      {} as JwtVerifier,
    );
    vi.spyOn(service, 'access').mockResolvedValue({
      account: {} as AccountSnapshot,
      user: {
        userId: ADMIN_ID,
        sessionId: 'session',
        role: 'admin',
        roles: ['admin'],
        scopes: [],
        issuer: 'test',
        audience: 'test',
      },
    } as AccessDecision);
  });

  it('audits a real account status change transactionally', async () => {
    const snapshot = { id: TARGET_ID, status: 'suspended' } as AccountSnapshot;
    query
      .mockResolvedValueOnce([{ id: TARGET_ID, role: 'user', status: 'active' }])
      .mockResolvedValueOnce([{ snapshot }])
      .mockResolvedValueOnce([]);

    await expect(
      service.setStatus(TARGET_ID, 'suspended', 'Bearer token', '203.0.113.8'),
    ).resolves.toBe(snapshot);

    expect(transaction).toHaveBeenCalledOnce();
    expect(query).toHaveBeenCalledTimes(3);
    expect(query.mock.calls[2]?.[0]).toContain('INSERT INTO account_status_audit');
    expect(query.mock.calls[2]?.[1]).toEqual([
      ADMIN_ID,
      TARGET_ID,
      'BAN_USER',
      'active',
      'suspended',
      '203.0.113.8',
    ]);
  });

  it('rejects attempts to suspend another administrator', async () => {
    query.mockResolvedValueOnce([{ id: TARGET_ID, role: 'admin', status: 'active' }]);

    await expect(
      service.setStatus(TARGET_ID, 'suspended', 'Bearer token'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(query).toHaveBeenCalledOnce();
  });

  it('does not create an audit row when the requested status is already set', async () => {
    const snapshot = { id: TARGET_ID, status: 'active' } as AccountSnapshot;
    query
      .mockResolvedValueOnce([{ id: TARGET_ID, role: 'user', status: 'active' }])
      .mockResolvedValueOnce([{ snapshot }]);

    await expect(
      service.setStatus(TARGET_ID, 'active', 'Bearer token'),
    ).resolves.toBe(snapshot);
    expect(query).toHaveBeenCalledTimes(2);
  });

  it('rejects accounts pending verification', async () => {
    query.mockResolvedValueOnce([
      { id: TARGET_ID, role: 'user', status: 'pending_verification' },
    ]);

    await expect(
      service.setStatus(TARGET_ID, 'active', 'Bearer token'),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(query).toHaveBeenCalledOnce();
  });
});
