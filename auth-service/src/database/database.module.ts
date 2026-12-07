import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule, type TypeOrmModuleOptions } from '@nestjs/typeorm';
import { CreateAccounts1710000000000 } from './migrations/1710000000000-CreateAccounts.js';
import { CreateSessions1710000001000 } from './migrations/1710000001000-CreateSessions.js';
import { CreateRefreshTokens1710000001100 } from './migrations/1710000001100-CreateRefreshTokens.js';
import { CreateIdentities1710000001200 } from './migrations/1710000001200-CreateIdentities.js';
import { AccountEvents1793145600000 } from './migrations/1793145600000-AccountEvents.js';
import { LoginHistory1793577600000 } from './migrations/1793577600000-LoginHistory.js';
import { EmailOtpOutbox1794960000000 } from './migrations/1794960000000-EmailOtpOutbox.js';
import { AdminAccountReadModel1795050000000 } from './migrations/1795050000000-AdminAccountReadModel.js';

function asBoolean(
  value: boolean | string | undefined,
  defaultValue = false,
): boolean {
  if (value === undefined || value === null) return defaultValue;
  return value === true || value === 'true';
}

export const AUTH_MIGRATIONS = [
  CreateAccounts1710000000000,
  CreateSessions1710000001000,
  CreateRefreshTokens1710000001100,
  CreateIdentities1710000001200,
  AccountEvents1793145600000,
  LoginHistory1793577600000,
  EmailOtpOutbox1794960000000,
  AdminAccountReadModel1795050000000,
];

export function createAuthDatabaseOptions(
  config: ConfigService,
): TypeOrmModuleOptions {
  return {
    type: 'postgres',
    host: config.get<string>('DB_HOST', '127.0.0.1'),
    port: config.get<number>('DB_PORT', 5433),
    username: config.get<string>('AUTH_DB_USER', 'auth_service'),
    password: config.get<string>('AUTH_DB_PASSWORD', ''),
    database: config.get<string>('AUTH_DB_NAME', 'accounts'),
    autoLoadEntities: true,
    synchronize: false,
    logging:
      config.get<string>('NODE_ENV', 'development') === 'development' &&
      asBoolean(config.get<boolean | string>('TYPEORM_LOGGING', false)),
    migrationsRun: asBoolean(
      config.get<boolean | string>('TYPEORM_MIGRATIONS_RUN'),
      true,
    ),
    migrations: AUTH_MIGRATIONS,
    retryAttempts: 3,
    retryDelay: 1000,
  };
}

/** Explicit bootstrap command, independent of the normal startup flag. */
export function createAuthMigrationOptions(config: ConfigService): TypeOrmModuleOptions {
  return { ...createAuthDatabaseOptions(config), migrationsRun: true, synchronize: false, logging: false };
}

/** Auth-service owns the accounts database. */
@Module({
  imports: [
    ConfigModule,
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: createAuthDatabaseOptions,
    }),
  ],
})
export class DatabaseModule {}
