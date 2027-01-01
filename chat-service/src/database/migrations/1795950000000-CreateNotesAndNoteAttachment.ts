import type { MigrationInterface, QueryRunner } from 'typeorm';

export class CreateNotesAndNoteAttachment1795950000000 implements MigrationInterface {
  async up(runner: QueryRunner): Promise<void> {
    await runner.query(`
      CREATE TABLE IF NOT EXISTS notes (
        id uuid PRIMARY KEY,
        user_id uuid NOT NULL UNIQUE,
        content varchar(60) NULL CHECK (content IS NULL OR (char_length(content) BETWEEN 1 AND 60 AND content = btrim(content))),
        gif_url varchar(500) NULL CHECK (gif_url IS NULL OR gif_url ~ '^/chat/gifs/[a-z0-9_-]{1,40}\\.gif$'),
        created_at timestamptz NOT NULL DEFAULT date_trunc('milliseconds', clock_timestamp()),
        expires_at timestamptz NOT NULL,
        CHECK (content IS NOT NULL OR gif_url IS NOT NULL),
        CHECK (expires_at > created_at)
      );
      CREATE INDEX IF NOT EXISTS idx_notes_expires_created ON notes (expires_at DESC, created_at DESC);
      ALTER TABLE messages ADD COLUMN IF NOT EXISTS note_attachment jsonb NULL;
    `);
  }

  async down(runner: QueryRunner): Promise<void> {
    await runner.query(`
      ALTER TABLE messages DROP COLUMN IF EXISTS note_attachment;
      DROP TABLE IF EXISTS notes;
    `);
  }
}
