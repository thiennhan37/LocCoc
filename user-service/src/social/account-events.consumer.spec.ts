import { describe, expect, it, vi } from 'vitest';
import type { ConfigService } from '@nestjs/config';
import type { SocialRepository } from './social.repository.js';
import { AccountEventsConsumer } from './account-events.consumer.js';

describe('AccountEventsConsumer', () => {
  it('accepts retained account snapshots without role and projects newer snapshots', async () => {
    const repo = { project: vi.fn() } as unknown as SocialRepository;
    const consumer = new AccountEventsConsumer(repo, {} as ConfigService);
    const id = '11111111-1111-4111-8111-111111111111';

    await consumer.apply({
      eventType: 'ACCOUNT_CHANGED',
      aggregateId: id,
      version: 3,
      data: {
        id,
        email: 'user@example.com',
        phone: null,
        status: 'active',
        version: 3,
      },
    });

    expect(repo.project).toHaveBeenCalledWith(
      expect.objectContaining({ id, status: 'active' }),
    );
  });
});
