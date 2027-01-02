import { Inject, Injectable, Logger, type OnModuleDestroy, type OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { isISO8601, isUUID } from 'class-validator';
import { Kafka, type Consumer } from 'kafkajs';
import { ChatSocketService } from './chat-socket.service.js';

@Injectable()
export class PostEvents implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger(PostEvents.name);
  private readonly seen = new Set<string>();
  private consumer?: Consumer;
  private retry?: NodeJS.Timeout;
  private stopping = false;

  constructor(
    @Inject(ConfigService) private readonly config: ConfigService,
    @Inject(ChatSocketService) private readonly sockets: ChatSocketService,
  ) {}

  onModuleInit(): void {
    if (this.config.get('NODE_ENV') !== 'test') void this.start();
  }

  private async start(): Promise<void> {
    if (this.stopping || this.consumer) return;
    const kafka = new Kafka({
      clientId: 'chat-post-events',
      brokers: this.config.get<string>('KAFKA_BROKERS', '127.0.0.1:9092').split(',').map(s => s.trim()),
      retry: { retries: 3 },
    });
    const consumer = kafka.consumer({
      groupId: this.config.get<string>('CHAT_POST_CONSUMER_GROUP', 'chat-post-events-v1'),
    });
    this.consumer = consumer;
    consumer.on(consumer.events.CRASH, event => {
      if (!event.payload.restart) void this.restart(consumer);
    });
    try {
      await consumer.connect();
      if (this.stopping) return;
      await consumer.subscribe({ topic: this.config.get<string>('POST_EVENTS_TOPIC', 'post.events'), fromBeginning: false });
      if (this.stopping) return;
      await consumer.run({
        eachMessage: async ({ message }) => {
          await this.handle(message.headers?.eventType?.toString(), message.value);
        },
      });
    } catch {
      await this.restart(consumer);
    }
  }

  private async restart(consumer: Consumer): Promise<void> {
    if (this.consumer !== consumer) return;
    this.consumer = undefined;
    await consumer.disconnect().catch(() => {});
    if (this.stopping) return;
    this.log.warn('Post event consumer unavailable, retrying');
    this.retry = setTimeout(() => void this.start(), 5000);
    this.retry.unref();
  }

  async handle(type: string | undefined, value: Buffer | null): Promise<void> {
    if (this.stopping || type !== 'post.created' || !value || value.length > 1024) return;
    let event: Record<string, unknown>;
    try { event = JSON.parse(value.toString('utf8')) as Record<string, unknown>; }
    catch { return; }
    if (!event || Object.keys(event).length !== 4) return;
    const { eventId, postId, ownerId, createdAt } = event;
    if (typeof eventId !== 'string' || !isUUID(eventId) || typeof postId !== 'string' || !isUUID(postId)
      || typeof ownerId !== 'string' || !isUUID(ownerId) || typeof createdAt !== 'string'
      || !isISO8601(createdAt, { strict: true }) || this.seen.has(eventId)) return;
    // Hints are ephemeral. Bound the process-local replay window.
    this.seen.add(eventId);
    if (this.seen.size > 4096) this.seen.delete(this.seen.values().next().value!);
    await this.sockets.publishFeed({ postId, ownerId });
  }

  async onModuleDestroy(): Promise<void> {
    this.stopping = true;
    clearTimeout(this.retry);
    await this.consumer?.disconnect();
  }
}
