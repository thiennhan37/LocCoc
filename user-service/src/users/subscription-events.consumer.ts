import {
  Injectable,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { isUUID } from 'class-validator';
import { Kafka, type Consumer } from 'kafkajs';
import { SocialRepository } from '../social/social.repository.js';

interface SubscriptionEvent {
  eventId?: string;
  eventType?: string;
  timestamp?: string;
  data?: {
    userId?: string;
    tierCode?: string;
    tierName?: string | null;
    endDate?: string;
    expiresAt?: string;
  };
}

@Injectable()
export class SubscriptionEventsConsumer
  implements OnModuleInit, OnModuleDestroy
{
  private consumer?: Consumer;
  private timer?: ReturnType<typeof setInterval>;
  private busy = false;
  private stopping = false;
  private running?: Promise<void>;
  private readonly logger = new Logger(SubscriptionEventsConsumer.name);

  constructor(
    private readonly repo: SocialRepository,
    private readonly config: ConfigService,
  ) {}

  async apply(event: unknown): Promise<void> {
    const value = event as SubscriptionEvent | null;
    if (value?.eventType === 'SUBSCRIPTION_EXPIRED') return;
    const data = value?.data;
    const eventId = value?.eventId;
    const userId = data?.userId;
    const tierCode = data?.tierCode;
    const occurredAt = value?.timestamp ? new Date(value.timestamp) : null;
    const expiresAtValue = data?.expiresAt ?? data?.endDate;
    const expiresAt = expiresAtValue ? new Date(expiresAtValue) : null;
    if (
      !value ||
      typeof eventId !== 'string' ||
      !isUUID(eventId) ||
      !['TIER_OVERRIDDEN', 'TIER_UPGRADED'].includes(value.eventType ?? '') ||
      !occurredAt ||
      Number.isNaN(occurredAt.getTime()) ||
      !data ||
      typeof userId !== 'string' ||
      !isUUID(userId) ||
      typeof tierCode !== 'string' ||
      tierCode.length < 2 ||
      tierCode.length > 50 ||
      (data.tierName !== undefined &&
        data.tierName !== null &&
        typeof data.tierName !== 'string') ||
      !expiresAt ||
      Number.isNaN(expiresAt.getTime())
    ) {
      throw new Error('Invalid subscription event');
    }

    await this.repo.projectSubscription({
      eventId,
      userId,
      tierCode,
      tierName: data.tierName ?? null,
      expiresAt,
      occurredAt,
    });
  }

  onModuleInit(): void {
    if (this.config.get('NODE_ENV') === 'test') return;
    this.timer = setInterval(() => {
      if (this.busy || this.consumer || this.stopping) return;
      this.running = this.start().catch(() =>
        this.logger.warn('Subscription event consumer retry pending'),
      );
    }, 2000);
    this.timer.unref();
  }

  private async start(): Promise<void> {
    if (this.busy || this.consumer || this.stopping) return;
    this.busy = true;
    const consumer = new Kafka({
      clientId: 'user-service',
      brokers: this.config
        .get<string>('KAFKA_BROKERS', '127.0.0.1:9092')
        .split(','),
      retry: { retries: 2 },
    }).consumer({ groupId: 'user-service-subscriptions-v1' });
    try {
      await consumer.connect();
      await consumer.subscribe({
        topic: 'subscription.events',
        fromBeginning: true,
      });
      await consumer.run({
        eachMessage: async ({ message }) => {
          await this.apply(JSON.parse(message.value?.toString() ?? 'null'));
        },
      });
      this.consumer = consumer;
    } catch (error) {
      await consumer.disconnect();
      throw error;
    } finally {
      this.busy = false;
    }
  }

  async onModuleDestroy(): Promise<void> {
    this.stopping = true;
    if (this.timer) clearInterval(this.timer);
    await this.running;
    await this.consumer?.disconnect();
  }
}
