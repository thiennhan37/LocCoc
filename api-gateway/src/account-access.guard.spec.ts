import type { ExecutionContext } from '@nestjs/common';
import type { Reflector } from '@nestjs/core';
import { describe, expect, it, vi } from 'vitest';
import { GatewayAccountAccessGuard } from './account-access.guard.js';
import type { AccountAuthorityClient } from '@loccoc/common';

describe('GatewayAccountAccessGuard public password reset routes', () => {
  it.each(['/auth/forgot-password', '/auth/reset-password'])(
    'allows unauthenticated POST %s through to Auth Service',
    async (path) => {
      const authority = { access: vi.fn() };
      const reflector = { getAllAndOverride: vi.fn().mockReturnValue(false) };
      const guard = new GatewayAccountAccessGuard(
        authority as unknown as AccountAuthorityClient,
        reflector as unknown as Reflector,
      );
      const request = { path, method: 'POST', headers: {} };
      const context = {
        switchToHttp: () => ({ getRequest: () => request }),
        getHandler: () => vi.fn(),
        getClass: () => vi.fn(),
      } as unknown as ExecutionContext;

      await expect(guard.canActivate(context)).resolves.toBe(true);
      expect(authority.access).not.toHaveBeenCalled();
    },
  );
});
