import { describe, expect, it, vi } from 'vitest';
import type { ConfigService } from '@nestjs/config';
import type { SocialRepository } from '../social/social.repository.js';
import { SubscriptionEventsConsumer } from './subscription-events.consumer.js';

describe('SubscriptionEventsConsumer', () => {
  it('projects override events using their explicit UTC expiry', async () => {
    const repo = {
      projectSubscription: vi.fn(),
    } as unknown as SocialRepository;
    const consumer = new SubscriptionEventsConsumer(repo, {} as ConfigService);

    await consumer.apply({
      eventId: '33333333-3333-4333-8333-333333333333',
      eventType: 'TIER_OVERRIDDEN',
      timestamp: '2025-01-01T00:00:00.000Z',
      data: {
        userId: '11111111-1111-4111-8111-111111111111',
        tierCode: 'PRO',
        tierName: 'Professional',
        endDate: '2025-02-01T00:00:00',
        expiresAt: '2025-02-01T00:00:00.000Z',
      },
    });

    expect(repo.projectSubscription).toHaveBeenCalledWith(
      expect.objectContaining({
        tierCode: 'PRO',
        expiresAt: new Date('2025-02-01T00:00:00.000Z'),
      }),
    );
  });

  it('rejects events without an expiry', async () => {
    const repo = {
      projectSubscription: vi.fn(),
    } as unknown as SocialRepository;
    const consumer = new SubscriptionEventsConsumer(repo, {} as ConfigService);

    await expect(
      consumer.apply({
        eventId: '33333333-3333-4333-8333-333333333333',
        eventType: 'TIER_UPGRADED',
        timestamp: '2025-01-01T00:00:00.000Z',
        data: {
          userId: '11111111-1111-4111-8111-111111111111',
          tierCode: 'PRO',
        },
      }),
    ).rejects.toThrow('Invalid subscription event');
    expect(repo.projectSubscription).not.toHaveBeenCalled();
  });

  it('ignores expiration events so later tier changes can be consumed', async () => {
    const repo = {
      projectSubscription: vi.fn(),
    } as unknown as SocialRepository;
    const consumer = new SubscriptionEventsConsumer(repo, {} as ConfigService);

    await expect(
      consumer.apply({
        eventId: '33333333-3333-4333-8333-333333333333',
        eventType: 'SUBSCRIPTION_EXPIRED',
        timestamp: '2025-02-01T00:00:00.000Z',
        data: {
          userId: '11111111-1111-4111-8111-111111111111',
        },
      }),
    ).resolves.toBeUndefined();
    await consumer.apply({
      eventId: '44444444-4444-4444-8444-444444444444',
      eventType: 'TIER_UPGRADED',
      timestamp: '2025-02-01T00:00:01.000Z',
      data: {
        userId: '11111111-1111-4111-8111-111111111111',
        tierCode: 'PRO',
        tierName: 'Professional',
        endDate: '2025-03-01T00:00:00',
      },
    });

    expect(repo.projectSubscription).toHaveBeenCalledOnce();
  });
});
