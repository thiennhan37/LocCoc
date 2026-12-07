import {
  ForbiddenException,
  BadRequestException,
  Injectable,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DataSource } from 'typeorm';
import {
  JwtVerifier,
  type AccessDecision,
  type AccountSnapshot,
} from '@loccoc/common';

@Injectable()
export class AccountAccessService {
  constructor(
    private readonly db: DataSource,
    private readonly config: ConfigService,
    private readonly verifier: JwtVerifier,
  ) {}

  async access(
    authorization: string,
    allowSuspended = false,
  ): Promise<AccessDecision> {
    if (!authorization.startsWith('Bearer '))
      throw new UnauthorizedException('Authentication required');
    const p = this.verifier.verify(authorization.slice(7).trim(), {
      publicKey: this.config.getOrThrow<string>('JWT_PUBLIC_KEY'),
      issuer: this.config.get<string>('JWT_ISSUER', 'loccoc-auth'),
      audience: this.config.get<string>('JWT_AUDIENCE', 'loccoc-api'),
      kid: this.config.get<string>('JWT_KID', 'loccoc-2026-01'),
      algorithm: 'RS256',
    });
    const rows: { snapshot: AccountSnapshot; role: string }[] =
      await this.db.query(
        `
      SELECT account_snapshot(a) AS snapshot, a.role FROM accounts a JOIN sessions s ON s.user_id=a.id
      WHERE a.id=$1 AND s.id=$2 AND s.revoked_at IS NULL AND s.expires_at>now() AND a.deleted_at IS NULL`,
        [p.sub, p.sid],
      );
    const row = rows[0];
    if (!row) throw new UnauthorizedException('Session is unavailable');
    if (!allowSuspended && row.snapshot.status !== 'active')
      throw new ForbiddenException({
        code: 'ACCOUNT_UNAVAILABLE',
        message: 'Account is unavailable',
      });
    return {
      account: row.snapshot,
      user: {
        userId: p.sub,
        sessionId: p.sid,
        role: row.role,
        roles: [row.role],
        scopes: [],
        issuer: p.iss,
        audience: p.aud,
      },
    };
  }

  async pushSession(
    userId: string,
    sessionId: string,
  ): Promise<{ allowed: boolean }> {
    const rows: { allowed: boolean }[] = await this.db.query(
      `SELECT EXISTS(SELECT 1 FROM accounts a JOIN sessions s ON s.user_id=a.id
       WHERE a.id=$1 AND s.id=$2 AND a.status='active' AND a.deleted_at IS NULL
       AND s.revoked_at IS NULL AND s.expires_at>now()) AS allowed`,
      [userId, sessionId],
    );
    return { allowed: rows[0]?.allowed === true };
  }

  async snapshot(id: string): Promise<AccountSnapshot> {
    const rows: { snapshot: AccountSnapshot }[] = await this.db.query(
      'SELECT account_snapshot(a) AS snapshot FROM accounts a WHERE id=$1',
      [id],
    );
    if (!rows[0]) throw new NotFoundException('User not found');
    return rows[0].snapshot;
  }

  async remove(id: string, authorization: string): Promise<AccountSnapshot> {
    const { user } = await this.access(authorization);
    if (id !== user.userId && user.role !== 'admin')
      throw new NotFoundException('User not found');
    const rows: { id: string }[] = await this.db.query(
      'WITH removed AS (UPDATE accounts SET deleted_at=now(), updated_at=now() WHERE id=$1 AND deleted_at IS NULL RETURNING id) SELECT * FROM removed',
      [id],
    );
    if (!rows[0]) throw new NotFoundException('User not found');
    return this.snapshot(id);
  }

  async setStatus(
    id: string,
    status: 'active' | 'suspended',
    authorization: string,
    clientIp?: string,
  ): Promise<AccountSnapshot> {
    const { user } = await this.access(authorization);
    if (user.role !== 'admin' || id === user.userId)
      throw new ForbiddenException('Not permitted');
    return this.db.transaction(async (manager) => {
      const targets: { id: string; role: string; status: string }[] =
        await manager.query(
          `SELECT id, role::text AS role, status::text AS status FROM accounts
           WHERE id=$1 AND deleted_at IS NULL FOR UPDATE`,
          [id],
        );
      const target = targets[0];
      if (!target) throw new NotFoundException('User not found');
      if (target.role === 'admin')
        throw new ForbiddenException('Administrator accounts cannot be suspended');
      if (target.status === 'pending_verification')
        throw new BadRequestException('Pending accounts cannot be suspended or activated');
      if (target.status === status) {
        const snapshots: { snapshot: AccountSnapshot }[] = await manager.query(
          'SELECT account_snapshot(accounts) AS snapshot FROM accounts WHERE id=$1',
          [id],
        );
        return snapshots[0]!.snapshot;
      }

      const changed: { snapshot: AccountSnapshot }[] = await manager.query(
        `UPDATE accounts SET status=$2, updated_at=now() WHERE id=$1
         RETURNING account_snapshot(accounts) AS snapshot`,
        [id, status],
      );
      const action = status === 'suspended' ? 'BAN_USER' : 'UNBAN_USER';
      await manager.query(
        `INSERT INTO account_status_audit
          (admin_id,target_user_id,action,previous_status,new_status,ip_address)
         VALUES($1,$2,$3,$4,$5,$6)`,
        [user.userId, id, action, target.status, status, clientIp ?? null],
      );
      return changed[0]!.snapshot;
    });
  }
}
