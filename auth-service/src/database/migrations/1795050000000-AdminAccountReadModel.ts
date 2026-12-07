import type { MigrationInterface, QueryRunner } from 'typeorm';

export class AdminAccountReadModel1795050000000 implements MigrationInterface {
  async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE OR REPLACE FUNCTION account_snapshot(a accounts) RETURNS jsonb LANGUAGE sql AS $$
        SELECT jsonb_build_object('id', a.id, 'email', a.email, 'phone', a.phone,
          'role', a.role::text,
          'status', CASE WHEN a.deleted_at IS NOT NULL THEN 'deleted' ELSE a.status::text END,
          'version', a.account_version)
      $$;
      CREATE TABLE account_status_audit (
        id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        admin_id uuid NOT NULL REFERENCES accounts(id),
        target_user_id uuid NOT NULL REFERENCES accounts(id),
        action varchar(16) NOT NULL CHECK(action IN ('BAN_USER','UNBAN_USER')),
        previous_status varchar(32) NOT NULL,
        new_status varchar(32) NOT NULL,
        ip_address varchar(45),
        created_at timestamptz NOT NULL DEFAULT now()
      );
      CREATE INDEX idx_account_status_audit_target ON account_status_audit(target_user_id, created_at DESC);
      UPDATE accounts SET updated_at=now();
    `);
  }

  async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      DROP TABLE account_status_audit;
      CREATE OR REPLACE FUNCTION account_snapshot(a accounts) RETURNS jsonb LANGUAGE sql AS $$
        SELECT jsonb_build_object('id', a.id, 'email', a.email, 'phone', a.phone,
          'status', CASE WHEN a.deleted_at IS NOT NULL THEN 'deleted' ELSE a.status::text END,
          'version', a.account_version)
      $$;
    `);
  }
}
