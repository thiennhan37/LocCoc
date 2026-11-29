import { BadRequestException, Inject, Injectable, Logger, NotFoundException } from '@nestjs/common';
import { ChatPolicy } from '../chat/chat.policy.js';
import { ChatRepository } from '../chat/chat.repository.js';
import { ChatService } from '../chat/chat.service.js';
import { CHAT_EVENTS, type ChatEvents, type NoteAttachment, type SafePeer } from '../chat/chat.types.js';
import { listPresetGifs, normalizePresetGifUrl, type PresetGif } from './gif-catalog.js';
import type { ReplyNoteDto, UpsertNoteDto } from './notes.dto.js';
import { NotesRepository, type StoredNote } from './notes.repository.js';

export interface NoteView {
  id: string;
  userId: string;
  author: SafePeer;
  mine: boolean;
  content: string | null;
  gifUrl: string | null;
  createdAt: string;
  expiresAt: string;
}

@Injectable()
export class NotesService {
  private readonly logger = new Logger(NotesService.name);

  constructor(
    @Inject(NotesRepository) private readonly notes: NotesRepository,
    @Inject(ChatRepository) private readonly chatRepo: ChatRepository,
    @Inject(ChatService) private readonly chatService: ChatService,
    @Inject(ChatPolicy) private readonly policy: ChatPolicy,
    @Inject(CHAT_EVENTS) private readonly events: ChatEvents,
  ) {}

  private toView(note: StoredNote, author: SafePeer, viewerId: string): NoteView {
    return {
      id: note.id,
      userId: note.userId,
      author,
      mine: note.userId.toLowerCase() === viewerId.toLowerCase(),
      content: note.content,
      gifUrl: note.gifUrl,
      createdAt: note.createdAt,
      expiresAt: note.expiresAt,
    };
  }

  private notifyFriends(recipientIds: string[], event: 'note:updated' | 'note:deleted', payload: unknown): void {
    if (!this.events.publishNote || recipientIds.length === 0) return;
    void this.events.publishNote(recipientIds, event, payload).catch(() =>
      this.logger.warn('Realtime note event delivery skipped'),
    );
  }

  async upsert(userId: string, dto: UpsertNoteDto, authorization: string): Promise<{ note: NoteView }> {
    const content = dto.content ?? null;
    const gifUrl = normalizePresetGifUrl(dto.gifUrl);
    if (dto.gifUrl !== undefined && dto.gifUrl !== null && gifUrl === null) {
      throw new BadRequestException('Invalid preset GIF URL');
    }
    if (content === null && gifUrl === null) {
      throw new BadRequestException('Note must include text/emoji or a preset GIF');
    }
    const audience = await this.policy.audience(authorization);
    const selfAuthor = audience.authors.get(userId.toLowerCase());
    if (!selfAuthor) {
      throw new BadRequestException('Choose your username before posting a note');
    }
    const stored = await this.notes.upsert(userId, content, gifUrl);
    const view = this.toView(stored, selfAuthor, userId);
    const recipients = [...audience.authors.keys()];
    this.notifyFriends(recipients, 'note:updated', { note: { ...view, mine: false } });
    return { note: view };
  }

  async list(userId: string, authorization: string): Promise<{ myNote: NoteView | null; data: NoteView[] }> {
    const audience = await this.policy.audience(authorization);
    const active = await this.notes.listActive([...audience.authors.keys()]);
    let myNote: NoteView | null = null;
    const friendNotes: NoteView[] = [];
    for (const row of active) {
      const author = audience.authors.get(row.userId.toLowerCase());
      if (!author) continue;
      const view = this.toView(row, author, userId);
      if (view.mine) {
        myNote = view;
      } else {
        friendNotes.push(view);
      }
    }
    return { myNote, data: friendNotes };
  }

  async remove(userId: string, authorization: string): Promise<void> {
    const deleted = await this.notes.deleteByUser(userId);
    if (!deleted) return;
    try {
      const audience = await this.policy.audience(authorization);
      this.notifyFriends([...audience.authors.keys()], 'note:deleted', { userId: userId.toLowerCase() });
    } catch {
      /* Deletion is already durable even if social audience is temporarily unreachable. */
    }
  }

  gifs(query?: string): { data: readonly PresetGif[] } {
    return { data: listPresetGifs(query) };
  }

  async reply(userId: string, noteId: string, dto: ReplyNoteDto, authorization: string) {
    const target = await this.notes.findActiveById(noteId);
    if (!target) {
      throw new NotFoundException('Note is no longer available');
    }
    if (target.userId.toLowerCase() === userId.toLowerCase()) {
      throw new BadRequestException('Cannot reply to your own note');
    }
    // Verify active friendship and block status via user-service.
    await this.policy.profile(authorization, target.userId);
    const conversationId = await this.chatRepo.openDirect(userId, target.userId);
    const noteAttachment: NoteAttachment = {
      noteId: target.id,
      authorId: target.userId,
      content: target.content,
      gifUrl: target.gifUrl,
      createdAt: target.createdAt,
    };
    const sent = await this.chatService.sendNoteReply(
      userId,
      conversationId,
      dto.clientMessageId,
      dto.text,
      authorization,
      noteAttachment,
    );
    return { conversationId, message: sent.message };
  }
}
