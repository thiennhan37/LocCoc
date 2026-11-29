import { Inject, Injectable } from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { DataSource } from 'typeorm';

export interface StoredNote {
  id: string;
  userId: string;
  content: string | null;
  gifUrl: string | null;
  createdAt: string;
  expiresAt: string;
}

const noteColumns = `id, user_id AS "userId", content, gif_url AS "gifUrl",
  created_at AS "createdAt", expires_at AS "expiresAt"`;

const normalizeNote = (row: StoredNote): StoredNote => ({
  ...row,
  createdAt: new Date(row.createdAt).toISOString(),
  expiresAt: new Date(row.expiresAt).toISOString(),
});

@Injectable()
export class NotesRepository {
  constructor(@Inject(DataSource) private readonly db: DataSource) {}

  async upsert(userId: string, content: string | null, gifUrl: string | null): Promise<StoredNote> {
    const canonicalUserId = userId.toLowerCase();
    const rows: StoredNote[] = await this.db.query(
      `INSERT INTO notes (id, user_id, content, gif_url, created_at, expires_at)
       VALUES ($1, $2, $3, $4, date_trunc('milliseconds', clock_timestamp()),
               date_trunc('milliseconds', clock_timestamp()) + interval '24 hours')
       ON CONFLICT (user_id) DO UPDATE SET
         id = EXCLUDED.id,
         content = EXCLUDED.content,
         gif_url = EXCLUDED.gif_url,
         created_at = EXCLUDED.created_at,
         expires_at = EXCLUDED.expires_at
       RETURNING ${noteColumns}`,
      [randomUUID(), canonicalUserId, content, gifUrl],
    );
    return normalizeNote(rows[0]!);
  }

  async listActive(userIds: string[]): Promise<StoredNote[]> {
    if (userIds.length === 0) return [];
    const normalized = [...new Set(userIds.map(id => id.toLowerCase()))];
    const rows: StoredNote[] = await this.db.query(
      `SELECT ${noteColumns} FROM notes
       WHERE user_id = ANY($1::uuid[]) AND expires_at > clock_timestamp()
       ORDER BY created_at DESC, id DESC`,
      [normalized],
    );
    return rows.map(normalizeNote);
  }

  async findActiveById(noteId: string): Promise<StoredNote | null> {
    const rows: StoredNote[] = await this.db.query(
      `SELECT ${noteColumns} FROM notes
       WHERE id = $1 AND expires_at > clock_timestamp()`,
      [noteId.toLowerCase()],
    );
    return rows[0] ? normalizeNote(rows[0]) : null;
  }

  async deleteByUser(userId: string): Promise<boolean> {
    const rows: { id: string }[] = await this.db.query(
      'DELETE FROM notes WHERE user_id = $1 RETURNING id',
      [userId.toLowerCase()],
    );
    return rows.length > 0;
  }
}
