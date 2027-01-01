import 'reflect-metadata';
import { BadRequestException, NotFoundException, ValidationPipe } from '@nestjs/common';
import { describe, expect, it, vi } from 'vitest';
import type { ChatEvents, MessageView, SafePeer } from '../chat/chat.types.js';
import { listPresetGifs, normalizePresetGifUrl, readPresetGifFile } from './gif-catalog.js';
import { ReplyNoteDto, UpsertNoteDto } from './notes.dto.js';
import type { StoredNote } from './notes.repository.js';
import { NotesService } from './notes.service.js';

const pipe = new ValidationPipe({
  whitelist: true,
  forbidNonWhitelisted: true,
  transform: true,
});

const selfId = '11111111-1111-4111-8111-111111111111';
const friendId = '22222222-2222-4222-8222-222222222222';
const selfPeer: SafePeer = {
  id: selfId,
  username: 'minhanh',
  displayName: 'Minh Anh',
  avatarUrl: 'https://cdn.example/self.png',
};
const friendPeer: SafePeer = {
  id: friendId,
  username: 'hoangnam',
  displayName: 'Hoàng Nam',
  avatarUrl: 'https://cdn.example/friend.png',
};

describe('Preset GIF catalog & DTO validation', () => {
  it('loads local preset GIFs and supports Vietnamese/English tag filtering without third-party APIs', () => {
    const all = listPresetGifs();
    expect(all.length).toBeGreaterThanOrEqual(15);
    expect(all[0]).toEqual(
      expect.objectContaining({
        id: expect.any(String),
        title: expect.any(String),
        url: expect.stringMatching(/^\/chat\/gifs\/[a-z0-9_-]+\.gif$/),
        tags: expect.any(Array),
      }),
    );

    const heartMatches = listPresetGifs('thả tim');
    expect(heartMatches.map((g) => g.id)).toContain('love');
    expect(listPresetGifs('tha tim').map((g) => g.id)).toContain('love');
    expect(listPresetGifs('sleepy').map((g) => g.id)).toContain('sleepy');
    expect(listPresetGifs('buon ngu').map((g) => g.id)).toContain('sleepy');

    const bytes = readPresetGifFile('happy.gif');
    expect(bytes).not.toBeNull();
    expect(bytes.subarray(0, 6).toString('ascii')).toBe('GIF89a');
    expect(() => readPresetGifFile('nonexistent.gif')).toThrow(NotFoundException);
  });

  it('enforces 60 Unicode characters, preset GIF allowlist, and rejects music/audio fields', async () => {
    const exact60 = '😊'.repeat(60);
    const valid = await pipe.transform(
      { content: exact60, gifUrl: 'https://gateway.local/chat/gifs/happy.gif' },
      { type: 'body', metatype: UpsertNoteDto },
    );
    expect(valid.content).toBe(exact60);
    expect(normalizePresetGifUrl(valid.gifUrl)).toBe('/chat/gifs/happy.gif');

    await expect(
      pipe.transform({ content: '😊'.repeat(61) }, { type: 'body', metatype: UpsertNoteDto }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      pipe.transform({ gifUrl: 'https://tenor.com/evil.gif' }, { type: 'body', metatype: UpsertNoteDto }),
    ).rejects.toThrow(BadRequestException);

    await expect(
      pipe.transform(
        { content: 'Xin chào', musicUrl: 'https://audio.example/song.mp3' },
        { type: 'body', metatype: UpsertNoteDto },
      ),
    ).rejects.toThrow(BadRequestException);
  });
});

describe('NotesService lifecycle & Reply-to-DM', () => {
  function createHarness() {
    const store = new Map<string, StoredNote>();
    const notesRepo = {
      upsert: vi.fn(async (userId: string, content: string | null, gifUrl: string | null): Promise<StoredNote> => {
        const createdAt = new Date('2026-11-29T10:00:00.000Z');
        const expiresAt = new Date(createdAt.getTime() + 24 * 60 * 60 * 1000);
        const existing = store.get(userId.toLowerCase());
        const saved: StoredNote = {
          id: existing?.id ?? `note-${store.size + 1}`,
          userId: userId.toLowerCase(),
          content,
          gifUrl,
          createdAt: createdAt.toISOString(),
          expiresAt: expiresAt.toISOString(),
        };
        store.set(userId.toLowerCase(), saved);
        return saved;
      }),
      listActive: vi.fn(async (userIds: string[]) =>
        userIds.map((id) => store.get(id.toLowerCase())).filter((n): n is StoredNote => Boolean(n)),
      ),
      findActiveById: vi.fn(async (id: string) => [...store.values()].find((n) => n.id === id) ?? null),
      deleteByUser: vi.fn(async (userId: string) => store.delete(userId.toLowerCase())),
    };
    const chatRepo = {
      openDirect: vi.fn(async () => 'conv-direct-1'),
    };
    const chatService = {
      sendNoteReply: vi.fn(async (_uid, conversationId, clientMessageId, text, _auth, noteAttachment) => {
        const message: MessageView = {
          id: 'msg-1',
          conversationId,
          senderId: _uid,
          clientMessageId,
          sequence: '1',
          text,
          postAttachment: null,
          noteAttachment,
          createdAt: '2026-11-29T10:05:00.000Z',
        };
        return { created: true, message };
      }),
    };
    const policy = {
      audience: vi.fn(async () => ({
        authors: new Map<string, SafePeer>([
          [selfId, selfPeer],
          [friendId, friendPeer],
        ]),
      })),
      profile: vi.fn(async () => friendPeer),
    };
    const events: ChatEvents = {
      publishMessage: vi.fn(async () => undefined),
      publishRead: vi.fn(async () => undefined),
      publishNote: vi.fn(async () => undefined),
    };
    const service = new NotesService(
      notesRepo as never,
      chatRepo as never,
      chatService as never,
      policy as never,
      events,
    );
    return { store, notesRepo, chatRepo, chatService, policy, events, service };
  }

  it('overwrites existing note on upsert (1 active note per user, 24h expiry) and broadcasts realtime events', async () => {
    const { service, events, store } = createHarness();

    await expect(service.upsert(selfId, {}, 'Bearer token')).rejects.toThrow(BadRequestException);

    const first = await service.upsert(
      selfId,
      { content: 'Đang code tính năng mới ☕', gifUrl: '/chat/gifs/coffee.gif' },
      'Bearer token',
    );
    expect(first.note.mine).toBe(true);
    expect(first.note.gifUrl).toBe('/chat/gifs/coffee.gif');
    expect(
      new Date(first.note.expiresAt).getTime() - new Date(first.note.createdAt).getTime(),
    ).toBe(24 * 60 * 60 * 1000);

    const overwritten = await service.upsert(
      selfId,
      { content: 'Xong việc rồi 🎉', gifUrl: null },
      'Bearer token',
    );
    expect(store.size).toBe(1);
    expect(overwritten.note.id).toBe(first.note.id);
    expect(overwritten.note.content).toBe('Xong việc rồi 🎉');
    expect(overwritten.note.gifUrl).toBeNull();
    expect(events.publishNote).toHaveBeenCalledWith(
      [selfId, friendId],
      'note:updated',
      expect.objectContaining({
        note: expect.objectContaining({ content: 'Xong việc rồi 🎉', mine: false }),
      }),
    );

    await service.remove(selfId, 'Bearer token');
    expect(store.size).toBe(0);
    expect(events.publishNote).toHaveBeenCalledWith([selfId, friendId], 'note:deleted', {
      userId: selfId,
    });
  });

  it('lists active notes separated into myNote and friend notes, and sends Reply-to-DM with quoted note metadata', async () => {
    const { service, notesRepo, chatRepo, chatService } = createHarness();
    await service.upsert(selfId, { content: 'Ghi chú của tôi' }, 'Bearer token');
    const friendStored = await notesRepo.upsert(friendId, 'Đi uống trà sữa không?', '/chat/gifs/party.gif');

    const feed = await service.list(selfId, 'Bearer token');
    expect(feed.myNote?.content).toBe('Ghi chú của tôi');
    expect(feed.data).toHaveLength(1);
    expect(feed.data[0]?.author.displayName).toBe('Hoàng Nam');

    await expect(
      service.reply(
        selfId,
        feed.myNote!.id,
        { clientMessageId: '00000000-0000-4000-8000-000000000099', text: 'Tự trả lời' } as ReplyNoteDto,
        'Bearer token',
      ),
    ).rejects.toThrow(BadRequestException);

    await expect(
      service.reply(
        selfId,
        'missing-note-id',
        { clientMessageId: '00000000-0000-4000-8000-000000000099', text: 'Alo' } as ReplyNoteDto,
        'Bearer token',
      ),
    ).rejects.toThrow(NotFoundException);

    const reply = await service.reply(
      selfId,
      friendStored.id,
      { clientMessageId: '00000000-0000-4000-8000-000000000001', text: 'Đi liền nhé!' },
      'Bearer token',
    );
    expect(chatRepo.openDirect).toHaveBeenCalledWith(selfId, friendId);
    expect(chatService.sendNoteReply).toHaveBeenCalledWith(
      selfId,
      'conv-direct-1',
      '00000000-0000-4000-8000-000000000001',
      'Đi liền nhé!',
      'Bearer token',
      expect.objectContaining({
        noteId: friendStored.id,
        authorId: friendId,
        content: 'Đi uống trà sữa không?',
        gifUrl: '/chat/gifs/party.gif',
      }),
    );
    expect(reply.conversationId).toBe('conv-direct-1');
    expect(reply.message.noteAttachment?.content).toBe('Đi uống trà sữa không?');
  });
});
