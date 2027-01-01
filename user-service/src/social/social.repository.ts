import {
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { DataSource, EntityManager } from 'typeorm';
import type { AccountSnapshot } from '@loccoc/common';
import type { PageDto } from './social.dto.js';
import { writeDisplayName } from '../users/display-name.writer.js';

export interface SafeProfile {
  id: string;
  username: string;
  displayName: string | null;
  avatarUrl: string | null;
  coverUrl: string | null;
  relationshipStatus:
    'SELF' | 'NONE' | 'FRIENDS' | 'OUTGOING_PENDING' | 'INCOMING_PENDING';
  friendRequestId: string | null;
}
export interface FriendRequest {
  id: string;
  senderId: string;
  receiverId: string;
  status: 'PENDING' | 'ACCEPTED' | 'REJECTED' | 'CANCELLED';
  createdAt: Date;
  resolvedAt: Date | null;
}
const requestColumns = `id, sender_id AS "senderId", receiver_id AS "receiverId", status,
  created_at AS "createdAt", resolved_at AS "resolvedAt"`;
export const safeColumns = `u.id,u.username,u.display_name AS "displayName",u.avatar_url AS "avatarUrl",u.cover_url AS "coverUrl",
  CASE WHEN u.id=$1 THEN 'SELF' WHEN f.id IS NOT NULL THEN 'FRIENDS' WHEN r.sender_id=$1 THEN 'OUTGOING_PENDING'
    WHEN r.receiver_id=$1 THEN 'INCOMING_PENDING' ELSE 'NONE' END AS "relationshipStatus",
  r.id AS "friendRequestId"`;
export const relations = `LEFT JOIN friendships f ON f.user_low_id=LEAST($1::uuid,u.id) AND f.user_high_id=GREATEST($1::uuid,u.id)
  LEFT JOIN friend_requests r ON LEAST(r.sender_id,r.receiver_id)=LEAST($1::uuid,u.id)
    AND GREATEST(r.sender_id,r.receiver_id)=GREATEST($1::uuid,u.id) AND r.status='PENDING'`;
export const visible = `u.id<>$1 AND u.username IS NOT NULL AND u.deleted_at IS NULL AND u.account_status='active'
  AND NOT EXISTS(SELECT 1 FROM user_blocks b WHERE (b.blocker_id=$1 AND b.blocked_id=u.id)
    OR (b.blocked_id=$1 AND b.blocker_id=u.id))`;

@Injectable()
export class SocialRepository {
  constructor(@Optional() private readonly db?: DataSource) {}

  async project(a: AccountSnapshot): Promise<void> {
    await this.db!.query(
      `INSERT INTO users(id,email,phone,role,account_status,account_version,deleted_at)
      VALUES($1,$2,$3,COALESCE($4::varchar,'user'),$5::varchar,$6,CASE WHEN $5::varchar='deleted' THEN now() ELSE NULL END)
      ON CONFLICT(id) DO UPDATE SET email=EXCLUDED.email, phone=EXCLUDED.phone,
        role=CASE WHEN $4::varchar IS NULL THEN users.role ELSE EXCLUDED.role END,
        account_status=EXCLUDED.account_status, account_version=EXCLUDED.account_version,
        deleted_at=CASE WHEN EXCLUDED.account_status='deleted' THEN COALESCE(users.deleted_at,now()) ELSE NULL END,
        updated_at=now() WHERE users.account_version<EXCLUDED.account_version`,
      [a.id, a.email, a.phone, a.role, a.status, a.version],
    );
  }

  async projectSubscription(event: {
    eventId: string;
    userId: string;
    tierCode: string;
    tierName: string | null;
    expiresAt: Date;
    occurredAt: Date;
  }): Promise<void> {
    await this.db!.query(
      `INSERT INTO user_subscription_projection(user_id,tier_code,tier_name,expires_at,event_id,updated_at)
       VALUES($1,$2,$3,$4,$5,$6)
       ON CONFLICT(user_id) DO UPDATE SET tier_code=EXCLUDED.tier_code,tier_name=EXCLUDED.tier_name,
         expires_at=EXCLUDED.expires_at,event_id=EXCLUDED.event_id,updated_at=EXCLUDED.updated_at
       WHERE user_subscription_projection.updated_at<=EXCLUDED.updated_at`,
      [event.userId, event.tierCode, event.tierName, event.expiresAt, event.eventId, event.occurredAt],
    );
  }

  async claim(
    id: string,
    username: string,
    displayName?: string,
  ): Promise<void> {
    try {
      await this.db!.transaction(async (manager) => {
        const rows: { id: string }[] = await manager.query(
          `SELECT id FROM users WHERE id=$1 AND username IS NULL
           AND deleted_at IS NULL AND account_status='active' FOR UPDATE`,
          [id],
        );
        if (!rows.length)
          throw new ConflictException({
            code: 'USERNAME_ALREADY_SET',
            message: 'Username has already been set',
          });
        if (displayName?.trim()) {
          await writeDisplayName(manager, id, displayName, {
            id,
            type: 'USER',
          });
        }
        await manager.query(
          'UPDATE users SET username=$2,updated_at=now() WHERE id=$1',
          [id, username],
        );
      });
    } catch (e) {
      if (this.code(e) === '23505')
        throw new ConflictException({
          code: 'USERNAME_TAKEN',
          message: 'Username is already taken',
        });
      throw e;
    }
  }

  async ready(id: string): Promise<void> {
    const rows: { username: string | null; account_status: string }[] =
      await this.db!.query(
        'SELECT username,account_status FROM users WHERE id=$1 AND deleted_at IS NULL',
        [id],
      );
    this.assertReady(rows[0]);
  }

  // One snapshot and a short-circuiting semi-join rather than counting the
  // entire friend list just to distinguish cold start from a cache miss.
  async hasRecommendationFriends(id: string): Promise<boolean> {
    const [viewer]: { account_status: string; username: string | null; hasFriends: boolean }[] =
      await this.db!.query(
        `SELECT v.account_status,v.username,EXISTS (
          SELECT 1 FROM (
            SELECT user_high_id AS id FROM friendships WHERE user_low_id=$1
            UNION ALL
            SELECT user_low_id FROM friendships WHERE user_high_id=$1
          ) f JOIN users u ON u.id=f.id WHERE ${visible}
        ) AS "hasFriends"
        FROM users v WHERE v.id=$1 AND v.deleted_at IS NULL`,
        [id],
      );
    this.assertReady(viewer);
    return viewer!.hasFriends;
  }

  private assertReady(viewer?: { username: string | null; account_status: string }): void {
    if (!viewer || viewer.account_status !== 'active')
      throw new ForbiddenException('Account is unavailable');
    if (!viewer.username)
      throw new ForbiddenException({
        code: 'USERNAME_REQUIRED',
        message: 'Choose your username first',
      });
  }

  async profiles(
    id: string,
    page: PageDto,
    kind: 'search' | 'friends',
    term = '',
  ) {
    // Prefix parameter escapes SQL LIKE metacharacters; username '_' is literal.
    const prefix = term.replace(/[\\%_]/g, '\\$&') + '%';
    const rows: SafeProfile[] = await this.db!.query(
      `SELECT ${safeColumns} FROM users u ${relations}
      WHERE ${visible} AND $2::text IS NOT NULL AND ${kind === 'friends' ? 'f.id IS NOT NULL' : "u.username LIKE $2 ESCAPE E'\\\\'"}
      ORDER BY (u.username=$3) DESC,u.username,u.id LIMIT $4 OFFSET $5`,
      [id, prefix, term, page.limit + 1, (page.page - 1) * page.limit],
    );
    return {
      data: rows.slice(0, page.limit),
      page: page.page,
      limit: page.limit,
      hasMore: rows.length > page.limit,
    };
  }

  async summary(id: string): Promise<{ friendCount: number }> {
    const [row]: { friendCount: number }[] = await this.db!.query(
      `SELECT count(*)::int AS "friendCount" FROM users u ${relations}
       WHERE ${visible} AND f.id IS NOT NULL`,
      [id],
    );
    return row!;
  }

  async feedAuthors(id: string): Promise<{id: string; username: string; displayName: string | null}[]> {
    const rows: {id: string; username: string; displayName: string | null}[] = await this.db!.query(
      `SELECT u.id,u.username,u.display_name AS "displayName" FROM users u
       LEFT JOIN friendships f ON f.user_low_id=LEAST($1::uuid,u.id) AND f.user_high_id=GREATEST($1::uuid,u.id)
       WHERE (u.id=$1 OR f.id IS NOT NULL) AND u.username IS NOT NULL
         AND u.deleted_at IS NULL AND u.account_status='active'
         AND NOT EXISTS(SELECT 1 FROM user_blocks b WHERE (b.blocker_id=$1 AND b.blocked_id=u.id) OR (b.blocked_id=$1 AND b.blocker_id=u.id))
       ORDER BY u.id LIMIT 10002`, [id]);
    if (rows.length > 10001) throw new ConflictException('Feed audience exceeds supported size');
    return rows;
  }

  async profile(id: string, target: string): Promise<SafeProfile> {
    const rows: SafeProfile[] = await this.db!.query(
      `SELECT ${safeColumns} FROM users u ${relations} WHERE ${visible} AND u.id=$2`,
      [id, target],
    );
    if (!rows[0]) throw new NotFoundException('User not found');
    return rows[0];
  }

  async profileByUsername(id: string, username: string): Promise<SafeProfile> {
    const rows: SafeProfile[] = await this.db!.query(
      `SELECT ${safeColumns} FROM users u ${relations}
       WHERE u.username=$2 AND u.deleted_at IS NULL AND u.account_status='active'
       AND NOT EXISTS(SELECT 1 FROM user_blocks b WHERE
         (b.blocker_id=$1 AND b.blocked_id=u.id) OR (b.blocked_id=$1 AND b.blocker_id=u.id))`,
      [id, username],
    );
    if (!rows[0]) throw new NotFoundException('User not found');
    return rows[0];
  }

  async requests(
    id: string,
    page: PageDto,
    direction: 'incoming' | 'outgoing',
  ) {
    const ownerColumn = direction === 'incoming' ? 'receiver_id' : 'sender_id';
    const peerColumn = direction === 'incoming' ? 'sender_id' : 'receiver_id';
    const rows: (FriendRequest & {
      peer: Pick<SafeProfile, 'id' | 'username' | 'displayName' | 'avatarUrl'>;
    })[] = await this.db!.query(
      `SELECT
      r.id,r.sender_id AS "senderId",r.receiver_id AS "receiverId",r.status,r.created_at AS "createdAt",r.resolved_at AS "resolvedAt",
      jsonb_build_object('id',u.id,'username',u.username,'displayName',u.display_name,'avatarUrl',u.avatar_url) AS peer
      FROM friend_requests r JOIN users u ON u.id=r.${peerColumn}
      WHERE r.${ownerColumn}=$1 AND r.status='PENDING' AND ${visible}
      ORDER BY r.created_at DESC,r.id LIMIT $2 OFFSET $3`,
      [id, page.limit + 1, (page.page - 1) * page.limit],
    );
    return {
      data: rows.slice(0, page.limit),
      page: page.page,
      limit: page.limit,
      hasMore: rows.length > page.limit,
    };
  }

  async requestDetail(id: string, requestId: string): Promise<FriendRequest> {
    const rows: FriendRequest[] = await this.db!.query(
      `SELECT ${requestColumns} FROM friend_requests WHERE id=$1 AND (sender_id=$2 OR receiver_id=$2)`,
      [requestId, id],
    );
    if (!rows[0]) throw new NotFoundException('Friend request not found');
    return rows[0];
  }
  async requestPeer(id: string, requestId: string): Promise<string> {
    const rows: FriendRequest[] = await this.db!.query(
      `SELECT ${requestColumns} FROM friend_requests WHERE id=$1 AND (sender_id=$2 OR receiver_id=$2)`,
      [requestId, id],
    );
    if (!rows[0]) throw new NotFoundException('Friend request not found');
    return rows[0].senderId === id ? rows[0].receiverId : rows[0].senderId;
  }

  async send(id: string, target: string): Promise<FriendRequest> {
    if (id === target)
      throw new ConflictException({
        code: 'SELF_REQUEST',
        message: 'Cannot send a request to yourself',
      });
    return this.transaction(async (m) => {
      await this.assertUsers(m, id, target);
      await m.query('SELECT lock_social_pair($1,$2)', [id, target]);
      await this.assertPair(m, id, target);
      const friends: { id: string }[] = await m.query(
        'SELECT id FROM friendships WHERE user_low_id=LEAST($1::uuid,$2::uuid) AND user_high_id=GREATEST($1::uuid,$2::uuid)',
        [id, target],
      );
      if (friends.length) this.changed();
      const pending: { id: string }[] = await m.query(
        "SELECT id FROM friend_requests WHERE LEAST(sender_id,receiver_id)=LEAST($1::uuid,$2::uuid) AND GREATEST(sender_id,receiver_id)=GREATEST($1::uuid,$2::uuid) AND status='PENDING'",
        [id, target],
      );
      if (pending.length) this.changed();
      const rows: FriendRequest[] = await m.query(
        `INSERT INTO friend_requests(sender_id,receiver_id) VALUES($1,$2) RETURNING ${requestColumns}`,
        [id, target],
      );
      return rows[0]!;
    });
  }

  async resolve(
    id: string,
    requestId: string,
    action: 'ACCEPTED' | 'REJECTED' | 'CANCELLED',
  ): Promise<FriendRequest> {
    return this.transaction(async (m) => {
      const rows: FriendRequest[] = await m.query(
        `SELECT ${requestColumns} FROM friend_requests WHERE id=$1`,
        [requestId],
      );
      const r = rows[0];
      if (
        !r ||
        (action === 'CANCELLED' ? r.senderId !== id : r.receiverId !== id)
      )
        throw new NotFoundException('Friend request not found');
      if (r.status !== 'PENDING') this.changed();
      await m.query('SELECT lock_social_pair($1,$2)', [
        r.senderId,
        r.receiverId,
      ]);
      await this.assertPair(m, r.senderId, r.receiverId);
      const updated: FriendRequest[] = await m.query(
        `WITH resolved AS (UPDATE friend_requests SET status=$2,resolved_at=now() WHERE id=$1 AND status='PENDING' RETURNING ${requestColumns}) SELECT * FROM resolved`,
        [requestId, action],
      );
      if (!updated[0]) this.changed();
      if (action === 'ACCEPTED')
        await m.query(
          'INSERT INTO friendships(user_low_id,user_high_id) VALUES(LEAST($1::uuid,$2::uuid),GREATEST($1::uuid,$2::uuid))',
          [r.senderId, r.receiverId],
        );
      if (action !== 'ACCEPTED')
        await this.cooldown(
          m,
          r.senderId,
          r.receiverId,
          action === 'REJECTED' ? 'REJECT' : 'CANCEL',
          action === 'REJECTED' ? 30 : 7,
        );
      return updated[0]!;
    });
  }

  async block(id: string, target: string): Promise<void> {
    if (id === target) throw new ConflictException('Cannot block yourself');
    await this.transaction(async (m) => {
      await this.assertUsers(m, id, target);
      await m.query('SELECT lock_social_pair($1,$2)', [id, target]);
      await m.query(
        'INSERT INTO user_blocks(blocker_id,blocked_id) VALUES($1,$2) ON CONFLICT DO NOTHING',
        [id, target],
      );
      if (await this.removePair(m, id, target))
        await this.cooldown(m, id, target, 'UNFRIEND', 30);
      await m.query(
        "UPDATE friend_requests SET status='CANCELLED',resolved_at=now() WHERE status='PENDING' AND LEAST(sender_id,receiver_id)=LEAST($1::uuid,$2::uuid) AND GREATEST(sender_id,receiver_id)=GREATEST($1::uuid,$2::uuid)",
        [id, target],
      );
    });
  }
  async unblock(id: string, target: string): Promise<void> {
    await this.transaction(async (m) => {
      if (id === target) throw new NotFoundException('User not found');
      // Preserve idempotence for unavailable targets; only lock existing users.
      const exists: { id: string }[] = await m.query(
        'SELECT id FROM users WHERE id=$1',
        [target],
      );
      if (!exists.length) return;
      await m.query('SELECT lock_social_pair($1,$2)', [id, target]);
      await m.query(
        'DELETE FROM user_blocks WHERE blocker_id=$1 AND blocked_id=$2',
        [id, target],
      );
    });
  }
  async unfriend(id: string, target: string): Promise<void> {
    await this.transaction(async (m) => {
      if (id === target) throw new NotFoundException('User not found');
      await this.assertUsers(m, id, target);
      await m.query('SELECT lock_social_pair($1,$2)', [id, target]);
      await this.assertPair(m, id, target);
      const removed: { id: string }[] = await m.query(
        'WITH removed AS (DELETE FROM friendships WHERE user_low_id=LEAST($1::uuid,$2::uuid) AND user_high_id=GREATEST($1::uuid,$2::uuid) RETURNING id) SELECT id FROM removed',
        [id, target],
      );
      // Retrying an already completed unfriend must not extend its cooldown.
      if (removed.length) await this.cooldown(m, id, target, 'UNFRIEND', 30);
    });
  }
  async blocks(id: string, page: PageDto) {
    const rows: Pick<
      SafeProfile,
      'id' | 'username' | 'displayName' | 'avatarUrl'
    >[] = await this.db!.query(
      `SELECT u.id,u.username,u.display_name AS "displayName",u.avatar_url AS "avatarUrl"
      FROM user_blocks b JOIN users u ON u.id=b.blocked_id WHERE b.blocker_id=$1 AND u.deleted_at IS NULL
      ORDER BY b.created_at DESC,u.id LIMIT $2 OFFSET $3`,
      [id, page.limit + 1, (page.page - 1) * page.limit],
    );
    return {
      data: rows.slice(0, page.limit),
      page: page.page,
      limit: page.limit,
      hasMore: rows.length > page.limit,
    };
  }
  private async removePair(m: EntityManager, id: string, target: string) {
    const removed: { id: string }[] = await m.query(
      'WITH removed AS (DELETE FROM friendships WHERE user_low_id=LEAST($1::uuid,$2::uuid) AND user_high_id=GREATEST($1::uuid,$2::uuid) RETURNING id) SELECT id FROM removed',
      [id, target],
    );
    return removed.length > 0;
  }
  private async cooldown(
    m: EntityManager,
    a: string,
    b: string,
    reason: string,
    days: number,
  ) {
    await m.query(
      `INSERT INTO suggestion_feedback(viewer_id,target_id,reason,expires_at)
      VALUES($1,$2,$3,clock_timestamp()+$4*interval '1 day'),($2,$1,$3,clock_timestamp()+$4*interval '1 day')
      ON CONFLICT(viewer_id,target_id,reason) DO UPDATE SET expires_at=EXCLUDED.expires_at`,
      [a, b, reason, days],
    );
  }
  private async assertUsers(m: EntityManager, id: string, target: string) {
    const users: { id: string }[] = await m.query(
      "SELECT id FROM users WHERE id IN ($1,$2) AND deleted_at IS NULL AND account_status='active' AND username IS NOT NULL",
      [id, target],
    );
    if (users.length !== 2) throw new NotFoundException('User not found');
  }
  private async assertPair(m: EntityManager, id: string, target: string) {
    await this.assertUsers(m, id, target);
    const blocks: { blocker_id: string }[] = await m.query(
      'SELECT blocker_id FROM user_blocks WHERE (blocker_id=$1 AND blocked_id=$2) OR (blocker_id=$2 AND blocked_id=$1)',
      [id, target],
    );
    if (blocks.length) throw new NotFoundException('User not found');
  }
  private code(e: unknown): string | undefined {
    return typeof e === 'object' && e !== null
      ? (e as { code?: string }).code
      : undefined;
  }
  private changed(): never {
    throw new ConflictException({
      code: 'FRIEND_REQUEST_STATE_CHANGED',
      message: 'Relationship changed. Refresh and try again.',
    });
  }
  private async transaction<T>(
    action: (m: EntityManager) => Promise<T>,
  ): Promise<T> {
    for (let attempt = 0; ; attempt++) {
      try {
        return await this.db!.transaction('SERIALIZABLE', action);
      } catch (e) {
        if (['40001', '40P01'].includes(this.code(e) ?? '') && attempt < 3)
          continue;
        if (['23505', '40001', '40P01'].includes(this.code(e) ?? ''))
          this.changed();
        throw e;
      }
    }
  }
}
