import { BadRequestException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { User } from './entities/user.entity.js';
import { writeDisplayName, type ProfileActor } from './display-name.writer.js';
import type { UpdateUserDto } from './dto/update-user.dto.js';
import { isMediaStorageOrigin } from '../media/media.policy.js';

@Injectable()
export class UsersRepository {
  constructor(
    @InjectRepository(User)
    private readonly repo: Repository<User>,
  ) {}

  async findById(id: string): Promise<User | null> {
    return this.repo.findOne({ where: { id } });
  }

  async findCurrentSubscription(
    userId: string,
  ): Promise<{
    tierCode: string;
    tierName: string | null;
    expiresAt: Date;
  } | null> {
    const rows: {
      tierCode: string;
      tierName: string | null;
      expiresAt: Date;
    }[] = await this.repo.manager.query(
      `SELECT tier_code AS "tierCode",tier_name AS "tierName",expires_at AS "expiresAt"
       FROM user_subscription_projection
       WHERE user_id=$1 AND expires_at>now()`,
      [userId],
    );
    return rows[0] ?? null;
  }

  async findByEmail(email: string): Promise<User | null> {
    return this.repo.findOne({ where: { email } });
  }

  async findAll(
    page = 1,
    limit = 20,
    search?: string,
    role?: string,
    status?: string,
    tierCode?: string,
    includeDeleted = false,
  ): Promise<[User[], number]> {
    const qb = this.repo.createQueryBuilder('user');
    if (includeDeleted) qb.withDeleted();
    qb.leftJoin(
      'user_subscription_projection',
      'subscription_projection',
      'subscription_projection.user_id = user.id',
    );
    if (role) qb.andWhere('user.role = :role', { role });
    if (status) qb.andWhere('user.accountStatus = :status', { status });
    if (tierCode) {
      qb.andWhere(
        'subscription_projection.tier_code = :tierCode AND subscription_projection.expires_at > now()',
        { tierCode },
      );
    }
    if (search && search.trim()) {
      const term = `%${search.trim()}%`;
      qb.andWhere(
        '(user.displayName ILIKE :term OR user.email ILIKE :term OR user.username ILIKE :term)',
        { term },
      );
    }
    qb.skip((page - 1) * limit)
      .take(limit)
      .orderBy('user.createdAt', 'DESC');
    const [users, total] = await qb.getManyAndCount();
    if (users.length === 0) return [users, total];

    const projections: {
      user_id: string;
      tier_code: string;
      tier_name: string | null;
      expires_at: Date;
    }[] = await this.repo.manager.query(
      `SELECT user_id,tier_code,tier_name,expires_at
       FROM user_subscription_projection WHERE user_id = ANY($1::uuid[])`,
      [users.map((user) => user.id)],
    );
    const byUserId = new Map(projections.map((projection) => [projection.user_id, projection]));
    for (const user of users) {
      const projection = byUserId.get(user.id);
      user.currentTierCode = projection?.tier_code ?? null;
      user.currentTierName = projection?.tier_name ?? null;
      user.currentTierExpiresAt = projection?.expires_at ?? null;
    }
    return [users, total];
  }

  async updateProfile(
    id: string,
    data: UpdateUserDto,
    actor: ProfileActor = { id, type: 'USER' },
  ): Promise<User | null> {
    return this.repo.manager.transaction(async (manager) => {
      const users = manager.getRepository(User);
      const user = await users.findOne({
        where: { id },
        lock: { mode: 'pessimistic_write' },
      });
      if (!user) return null;
      if (data.displayName !== undefined) {
        await writeDisplayName(manager, id, data.displayName, actor);
      }
      // Reload after the shared writer to avoid saving stale name/cooldown fields.
      const updated = (await users.findOneBy({ id }))!;
      for (const field of ['avatarUrl', 'coverUrl'] as const) {
        const value = data[field];
        if (value === undefined) continue;
        if (value && value !== updated[field]) {
          const owned: { url: string }[] = await manager.query(
            'SELECT url FROM profile_media_objects WHERE url=$1',
            [value],
          );
          if (
            owned.length ||
            isMediaStorageOrigin(value, process.env.MEDIA_PUBLIC_BASE_URL ?? '')
          )
            throw new BadRequestException({
              code: 'INVALID_MEDIA',
              message: 'Use the upload endpoint for managed media',
            });
        }
        updated[field] = value || null;
      }
      if (data.phone !== undefined) updated.phone = data.phone;
      return users.save(updated);
    });
  }

  async displayNameHistory(id: string, page: number, limit: number) {
    return this.repo.manager.transaction('REPEATABLE READ', async (manager) => {
      const data: {
        id: string;
        actorId: string;
        actorType: string;
        oldName: string | null;
        newName: string;
        changedAt: Date;
      }[] = await manager.query(
        `SELECT id,actor_id AS "actorId",actor_type AS "actorType",old_name AS "oldName",
         new_name AS "newName",changed_at AS "changedAt" FROM display_name_changes
         WHERE user_id=$1 ORDER BY changed_at DESC,id DESC LIMIT $2 OFFSET $3`,
        [id, limit, (page - 1) * limit],
      );
      const [{ total }]: { total: string }[] = await manager.query(
        'SELECT count(*) AS total FROM display_name_changes WHERE user_id=$1',
        [id],
      );
      return { data, total: Number(total), page, limit };
    });
  }

  async softDelete(id: string): Promise<boolean> {
    const result = await this.repo.softDelete(id);
    return (result.affected ?? 0) > 0;
  }
}
