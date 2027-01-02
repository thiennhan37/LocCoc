import 'reflect-metadata';
import { randomUUID } from 'node:crypto';
import { ConfigService } from '@nestjs/config';
import { PostEvents } from './post-events.js';
import type { ChatSocketService } from './chat-socket.service.js';

it('accepts only post.created records and deduplicates concurrent and repeated event IDs', async () => {
  const publishFeed = vi.fn().mockResolvedValue(undefined);
  const worker = new PostEvents(new ConfigService(), { publishFeed } as unknown as ChatSocketService);
  const body = { eventId: randomUUID(), postId: randomUUID(), ownerId: randomUUID(), createdAt: new Date().toISOString() };
  const record = Buffer.from(JSON.stringify(body));
  await worker.handle('post.deleted', record);
  await worker.handle('post.created', Buffer.from('{'));
  await worker.handle('post.created', Buffer.from(JSON.stringify({ ...body, ownerId: 'bad' })));
  await worker.handle('post.created', Buffer.from(JSON.stringify({ ...body, caption: 'unexpected' })));
  expect(publishFeed).not.toHaveBeenCalled();
  await Promise.all([worker.handle('post.created', record), worker.handle('post.created', record)]);
  await worker.handle('post.created', record);
  expect(publishFeed).toHaveBeenCalledExactlyOnceWith({ postId: body.postId, ownerId: body.ownerId });
});
