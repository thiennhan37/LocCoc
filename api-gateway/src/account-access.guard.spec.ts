import 'reflect-metadata';
import type { ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { describe, expect, it, vi } from 'vitest';
import { GatewayAccountAccessGuard } from './account-access.guard.js';

function makeContext(method: string, path: string, authorization?: string): ExecutionContext {
  const req: Record<string, unknown> = {
    method,
    path,
    headers: authorization ? { authorization } : {},
  };
  return {
    getHandler: () => ({}),
    getClass: () => ({}),
    switchToHttp: () => ({
      getRequest: () => req,
    }),
  } as unknown as ExecutionContext;
}

describe('GatewayAccountAccessGuard preset GIF & Notes access', () => {
  it('allows public GET /chat/gifs/<id>.gif while requiring auth on /chat/notes and non-GET gif paths', async () => {
    const access = vi.fn(async () => ({
      user: { sub: 'user-1', email: 'a@b.c', roles: ['USER'] },
    }));
    const reflector = {
      getAllAndOverride: vi.fn(() => false),
    } as unknown as Reflector;
    const guard = new GatewayAccountAccessGuard({ access } as never, reflector);

    expect(await guard.canActivate(makeContext('GET', '/chat/gifs/happy.gif'))).toBe(true);
    expect(access).not.toHaveBeenCalled();

    expect(await guard.canActivate(makeContext('GET', '/chat/notes', 'Bearer valid'))).toBe(true);
    expect(access).toHaveBeenCalledWith('Bearer valid');

    access.mockClear();
    expect(await guard.canActivate(makeContext('POST', '/chat/gifs/happy.gif', 'Bearer valid'))).toBe(true);
    expect(access).toHaveBeenCalledWith('Bearer valid');
  });
});
