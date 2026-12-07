import type { MigrationInterface, QueryRunner } from 'typeorm';

export class AdminUserProjection1795050000000 implements MigrationInterface {
  async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      ALTER TABLE users ADD COLUMN role varchar(32) NOT NULL DEFAULT 'user'
        CHECK(role IN ('user','moderator','admin'));
      CREATE TABLE user_subscription_projection (
        user_id uuid PRIMARY KEY,
        tier_code varchar(50) NOT NULL,
        tier_name varchar(100),
        expires_at timestamptz NOT NULL,
        event_id uuid NOT NULL,
        updated_at timestamptz NOT NULL
      );
      CREATE INDEX idx_subscription_projection_tier_expiry
        ON user_subscription_projection(tier_code, expires_at);
    `);
  }

  async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      DROP TABLE user_subscription_projection;
      ALTER TABLE users DROP COLUMN role;
    `);
  }
}
