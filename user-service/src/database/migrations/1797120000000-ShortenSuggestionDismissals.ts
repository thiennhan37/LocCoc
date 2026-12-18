import type { MigrationInterface, QueryRunner } from 'typeorm';

export class ShortenSuggestionDismissals1797120000000 implements MigrationInterface {
  async up(q: QueryRunner): Promise<void> {
    await q.query(`
      UPDATE suggestion_feedback
      SET expires_at=created_at+interval '14 days'
      WHERE reason='DISMISS'
        AND expires_at>statement_timestamp()
        AND expires_at>created_at+interval '14 days'
    `);
  }

  async down(): Promise<void> {
    // Converted expiry times cannot be recovered from the current rows.
  }
}
