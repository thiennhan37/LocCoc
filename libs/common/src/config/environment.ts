import { createPrivateKey, createPublicKey } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import Joi from "joi";

const fields = {
  NODE_ENV: Joi.string()
    .valid("development", "test", "production")
    .default("development"),
  GATEWAY_PORT: Joi.number().port().default(8080),
  AUTH_PORT: Joi.number().port().default(8000),
  USER_PORT: Joi.number().port().default(8081),
  NOTIFICATION_PORT: Joi.number().port().default(8084),
  NOTIFICATION_DB_NAME: Joi.string().default("notifications"),
  NOTIFICATION_DB_USER: Joi.string().required(),
  NOTIFICATION_DB_PASSWORD: Joi.string().required(),
  NOTIFICATION_CURSOR_SECRET: Joi.string().min(32).required(),
  FCM_ENABLED: Joi.string().valid("true", "false").default("false"),
  AUTH_SERVICE_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .default("http://127.0.0.1:8000"),
  NOTIFICATION_SERVICE_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .default("http://127.0.0.1:8084"),
  USER_SERVICE_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .default("http://127.0.0.1:8081"),
  POST_SERVICE_URL: Joi.string().uri({ scheme: ['http', 'https'] }).default('http://127.0.0.1:8089'),
  CHAT_SERVICE_URL: Joi.string()
    .uri({ scheme: ['http', 'https'] })
    .default('http://127.0.0.1:8083'),
  AI_SERVICE_URL: Joi.string()
    .uri({ scheme: ['http', 'https'] })
    .default('http://127.0.0.1:8087'),
  AI_SERVICE_TOKEN: Joi.string().allow("").min(32),
  AI_RATE_LIMIT_MAX: Joi.number().integer().positive().default(5),
  AI_RATE_LIMIT_WINDOW_MS: Joi.number().integer().positive().default(60000),
  INTERNAL_SERVICE_TOKEN: Joi.string().min(32),
  SERVICE_BIND_HOST: Joi.string().default("127.0.0.1"),
  KAFKA_BROKERS: Joi.string().default("127.0.0.1:9092"),
  ACCOUNT_EVENTS_TOPIC: Joi.string().default("account.events"),
  OTP_EVENTS_TOPIC: Joi.string().pattern(/^[A-Za-z0-9._-]+$/).invalid('.', '..').default('auth.email-otp.v1'),
  OTP_EVENT_SECRET: Joi.string().min(32).allow(''),
  OTP_CONSUMER_GROUP: Joi.string().pattern(/^[A-Za-z0-9._-]+$/).default('notification-email-otp-v1'),
  EMAIL_OTP_ENABLED: Joi.string().valid('true', 'false'),
  BREVO_MAIL_API_KEY: Joi.string().allow(''),
  BREVO_SENDER_EMAIL: Joi.string().email().allow(''),
  BREVO_SENDER_NAME: Joi.string().max(100).default('LocCoc'),
  KAFKA_SSL: Joi.string().valid('true', 'false').default('false'),
  KAFKA_SASL_USERNAME: Joi.string().allow(''),
  KAFKA_SASL_PASSWORD: Joi.string().allow(''),
  DISCOVERY_ENABLED: Joi.string().valid("true", "false").default("true"),
  DISCOVERY_RECOMMENDATION_ALGORITHM: Joi.string()
    .valid("cn_v1", "aa_pool_v1", "aa_retrieve_v1").default("cn_v1"),
  MEDIA_ENABLED: Joi.string().valid("true", "false").default("false"),
  MEDIA_S3_ENDPOINT: Joi.string().uri({ scheme: ["http", "https"] }).allow(""),
  MEDIA_S3_REGION: Joi.string().default("us-east-1"),
  MEDIA_S3_BUCKET: Joi.string().pattern(/^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$/).allow(""),
  MEDIA_S3_ACCESS_KEY: Joi.string().allow(""),
  MEDIA_S3_SECRET_KEY: Joi.string().allow(""),
  MEDIA_PUBLIC_BASE_URL: Joi.string().uri({ scheme: ["http", "https"] }).max(700).allow(""),
  MEDIA_ALLOWED_ORIGINS: Joi.string().allow("").default(""),
  DISCOVERY_CACHE_TTL_SECONDS: Joi.number()
    .integer()
    .min(30)
    .max(3600)
    .default(600),
  DISCOVERY_MAX_LAG_SECONDS: Joi.number().integer().min(1).max(600).default(30),
  NEO4J_HTTP_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .allow(""),
  NEO4J_USER: Joi.string().min(1).default("neo4j"),
  NEO4J_PASSWORD: Joi.string().min(8).allow(""),
  SOCIAL_GRAPH_EVENTS_TOPIC: Joi.string()
    .pattern(/^[A-Za-z0-9._-]+$/)
    .invalid(".", "..")
    .default("social.graph.events"),
  GRAPH_CONSUMER_GROUP: Joi.string()
    .pattern(/^[A-Za-z0-9._-]+$/)
    .default("user-service-graph-v1"),
  ADMIN_SERVICE_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .default("http://127.0.0.1:8086"),
  ADMIN_INTERNAL_GATEWAY_SECRET: Joi.string().min(32).allow(""),
  PAYMENT_SERVICE_URL: Joi.string()
    .uri({ scheme: ["http", "https"] })
    .default("http://127.0.0.1:8085"),
  PAYMENT_INTERNAL_GATEWAY_SECRET: Joi.string().min(32).allow(""),
  DB_HOST: Joi.string().hostname().required(),
  DB_PORT: Joi.number().port().default(5433),
  AUTH_DB_NAME: Joi.string().default("accounts"),
  AUTH_DB_USER: Joi.string().required(),
  AUTH_DB_PASSWORD: Joi.string().required(),
  USER_DB_NAME: Joi.string().default("users"),
  USER_DB_USER: Joi.string().required(),
  USER_DB_PASSWORD: Joi.string().required(),
  REDIS_URL: Joi.string()
    .uri({ scheme: ["redis", "rediss"] })
    .required(),
  // Password hashing (OWASP Argon2id baseline: 19 MiB, t=2, p=1).
  ARGON2_MEMORY_COST: Joi.number().integer().min(8192).default(19456),
  ARGON2_TIME_COST: Joi.number().integer().min(1).default(2),
  ARGON2_PARALLELISM: Joi.number().integer().min(1).default(1),
  ARGON2_HASH_LENGTH: Joi.number().integer().min(16).max(128).default(32),
  ARGON2_SALT_LENGTH: Joi.number().integer().min(8).max(64).default(16),
  // Backward-compatible service-prefixed aliases consumed by auth-service.
  AUTH_ARGON2_MEMORY_COST: Joi.number().integer().min(8192).default(19456),
  AUTH_ARGON2_TIME_COST: Joi.number().integer().min(1).default(2),
  AUTH_ARGON2_PARALLELISM: Joi.number().integer().min(1).default(1),
  AUTH_ARGON2_HASH_LENGTH: Joi.number().integer().min(16).max(128).default(32),
  COMMON_PASSWORDS: Joi.string().allow("").default(""),
  COMMON_PASSWORDS_PATH: Joi.string().allow("").default(""),
  LOGIN_MAX_ATTEMPTS: Joi.number().integer().positive().default(5),
  LOGIN_LOCK_BASE_SECONDS: Joi.number().integer().positive().default(1),
  LOGIN_LOCK_MAX_SECONDS: Joi.number().integer().positive().default(900),
  TYPEORM_LOGGING: Joi.boolean().truthy("true").falsy("false").default(false),
  TYPEORM_MIGRATIONS_RUN: Joi.boolean()
    .truthy("true")
    .falsy("false")
    .default(false),
  JWT_PRIVATE_KEY_PATH: Joi.string().allow("").default(""),
  JWT_PUBLIC_KEY_PATH: Joi.string().allow("").default(""),
  JWT_PRIVATE_KEY: Joi.string().allow("").default(""),
  JWT_PUBLIC_KEY: Joi.string().allow("").default(""),
  JWT_ACCESS_TTL_SECONDS: Joi.number().integer().positive().default(900),
  JWT_REFRESH_TTL_SECONDS: Joi.number().integer().positive().default(2592000),
  JWT_ISSUER: Joi.string().default("loccoc-auth"),
  JWT_AUDIENCE: Joi.string().default("loccoc-api"),
  JWT_KID: Joi.string()
    .pattern(/^[A-Za-z0-9._-]+$/)
    .default("loccoc-2026-01"),
  GOOGLE_CLIENT_IDS: Joi.string()
    .allow("")
    .pattern(/^[A-Za-z0-9._-]+(?:\s*,\s*[A-Za-z0-9._-]+)*$/)
    .default(""),
  APPLE_CLIENT_IDS: Joi.string()
    .allow("")
    .pattern(/^[A-Za-z0-9._-]+(?:\s*,\s*[A-Za-z0-9._-]+)*$/)
    .default(""),
  CORS_ORIGINS: Joi.string().required(),
  RATE_LIMIT_TTL_MS: Joi.number().integer().positive().default(60000),
  RATE_LIMIT_MAX: Joi.number().integer().positive().default(100),
};

const gatewayKeys = [
  "NODE_ENV",
  "GATEWAY_PORT",
  "POST_SERVICE_URL",
  "CHAT_SERVICE_URL",
  "AI_SERVICE_URL",
  "AI_SERVICE_TOKEN",
  "AI_RATE_LIMIT_MAX",
  "AI_RATE_LIMIT_WINDOW_MS",
  "AUTH_SERVICE_URL",
  "USER_SERVICE_URL",
  "NOTIFICATION_SERVICE_URL",
  "ADMIN_SERVICE_URL",
  "ADMIN_INTERNAL_GATEWAY_SECRET",
  "PAYMENT_SERVICE_URL",
  "PAYMENT_INTERNAL_GATEWAY_SECRET",
  "REDIS_URL",
  "CORS_ORIGINS",
  "RATE_LIMIT_TTL_MS",
  "RATE_LIMIT_MAX",
] as const;

const authKeys = [
  'OTP_EVENT_SECRET', 'OTP_EVENTS_TOPIC', 'KAFKA_SSL', 'KAFKA_SASL_USERNAME', 'KAFKA_SASL_PASSWORD',
  "NODE_ENV",
  "AUTH_PORT",
  "DB_HOST",
  "DB_PORT",
  "AUTH_DB_NAME",
  "AUTH_DB_USER",
  "AUTH_DB_PASSWORD",
  "REDIS_URL",
  "ARGON2_MEMORY_COST",
  "ARGON2_TIME_COST",
  "ARGON2_PARALLELISM",
  "ARGON2_HASH_LENGTH",
  "ARGON2_SALT_LENGTH",
  "AUTH_ARGON2_MEMORY_COST",
  "AUTH_ARGON2_TIME_COST",
  "AUTH_ARGON2_PARALLELISM",
  "AUTH_ARGON2_HASH_LENGTH",
  "COMMON_PASSWORDS",
  "COMMON_PASSWORDS_PATH",
  "LOGIN_MAX_ATTEMPTS",
  "LOGIN_LOCK_BASE_SECONDS",
  "LOGIN_LOCK_MAX_SECONDS",
  "TYPEORM_LOGGING",
  "TYPEORM_MIGRATIONS_RUN",
  "JWT_PRIVATE_KEY_PATH",
  "JWT_PUBLIC_KEY_PATH",
  "JWT_PRIVATE_KEY",
  "JWT_PUBLIC_KEY",
  "JWT_ACCESS_TTL_SECONDS",
  "JWT_REFRESH_TTL_SECONDS",
  "JWT_ISSUER",
  "JWT_AUDIENCE",
  "JWT_KID",
  "GOOGLE_CLIENT_IDS",
  "APPLE_CLIENT_IDS",
] as const;

const userKeys = [
  "MEDIA_ENABLED", "MEDIA_S3_ENDPOINT", "MEDIA_S3_REGION", "MEDIA_S3_BUCKET",
  "MEDIA_S3_ACCESS_KEY", "MEDIA_S3_SECRET_KEY", "MEDIA_PUBLIC_BASE_URL", "MEDIA_ALLOWED_ORIGINS",
  "DISCOVERY_ENABLED",
  "DISCOVERY_RECOMMENDATION_ALGORITHM",
  "DISCOVERY_CACHE_TTL_SECONDS",
  "DISCOVERY_MAX_LAG_SECONDS",
  "NEO4J_HTTP_URL",
  "NEO4J_USER",
  "NEO4J_PASSWORD",
  "SOCIAL_GRAPH_EVENTS_TOPIC",
  "GRAPH_CONSUMER_GROUP",
  "NODE_ENV",
  "USER_PORT",
  "DB_HOST",
  "DB_PORT",
  "USER_DB_NAME",
  "USER_DB_USER",
  "USER_DB_PASSWORD",
  "REDIS_URL",
  "TYPEORM_LOGGING",
  "TYPEORM_MIGRATIONS_RUN",
  "JWT_PUBLIC_KEY_PATH",
  "JWT_PUBLIC_KEY",
  "JWT_ISSUER",
  "JWT_AUDIENCE",
  "JWT_KID",
] as const;

const notificationKeys = [
  'OTP_EVENT_SECRET', 'OTP_EVENTS_TOPIC', 'OTP_CONSUMER_GROUP', 'EMAIL_OTP_ENABLED',
  'BREVO_MAIL_API_KEY', 'BREVO_SENDER_EMAIL', 'BREVO_SENDER_NAME',
  'KAFKA_SSL', 'KAFKA_SASL_USERNAME', 'KAFKA_SASL_PASSWORD',
  "NODE_ENV",
  "NOTIFICATION_PORT",
  "DB_HOST",
  "DB_PORT",
  "NOTIFICATION_DB_NAME",
  "NOTIFICATION_DB_USER",
  "NOTIFICATION_DB_PASSWORD",
  "NOTIFICATION_CURSOR_SECRET",
  "FCM_ENABLED",
  "TYPEORM_MIGRATIONS_RUN",
  "JWT_PUBLIC_KEY",
  "JWT_PUBLIC_KEY_PATH",
  "JWT_ISSUER",
  "JWT_AUDIENCE",
  "JWT_KID",
] as const;

export function validateNotificationEnvironment(
  input: Record<string, unknown>,
  serviceDirectory = process.cwd(),
): Record<string, unknown> {
  return validateFor(input, notificationKeys, "public", serviceDirectory);
}

type EnvironmentKey = keyof typeof fields;
type KeyRequirement = "none" | "public" | "pair";

export function validateGatewayEnvironment(
  input: Record<string, unknown>,
): Record<string, unknown> {
  return validateFor(input, gatewayKeys, "none");
}

export function validateAuthEnvironment(
  input: Record<string, unknown>,
  serviceDirectory = process.cwd(),
): Record<string, unknown> {
  return validateFor(input, authKeys, "pair", serviceDirectory);
}

export function validateUserEnvironment(
  input: Record<string, unknown>,
  serviceDirectory = process.cwd(),
): Record<string, unknown> {
  return validateFor(input, userKeys, "public", serviceDirectory);
}

function validateFor(
  input: Record<string, unknown>,
  keys: readonly EnvironmentKey[],
  keyRequirement: KeyRequirement,
  serviceDirectory = process.cwd(),
): Record<string, unknown> {
  const sharedKeys: readonly EnvironmentKey[] = [
    "INTERNAL_SERVICE_TOKEN",
    "SERVICE_BIND_HOST",
    "KAFKA_BROKERS",
    "ACCOUNT_EVENTS_TOPIC",
    "AUTH_SERVICE_URL",
  ];
  const schema = Joi.object(
    Object.fromEntries(
      [...new Set([...keys, ...sharedKeys])].map((key) => [key, fields[key]]),
    ),
  ).unknown(true);
  const { error, value } = schema.validate(input, { abortEarly: false });
  if (error)
    throw new Error(
      `Invalid environment: ${error.details.map((item) => item.path.join(".")).join(", ")}`,
    );

  const env = value as Record<string, string | number>;
  if (keys === gatewayKeys && env.NODE_ENV === "production") {
    const missing = ["ADMIN_INTERNAL_GATEWAY_SECRET", "PAYMENT_INTERNAL_GATEWAY_SECRET"]
      .filter((key) => typeof env[key] !== "string" || String(env[key]).length < 32);
    if (missing.length) throw new Error(`Invalid environment: ${missing.join(", ")} required in production`);
  }
  if (keys === userKeys && env.MEDIA_ENABLED === "true") {
    const missing = ["MEDIA_S3_ENDPOINT", "MEDIA_S3_BUCKET", "MEDIA_S3_ACCESS_KEY", "MEDIA_S3_SECRET_KEY", "MEDIA_PUBLIC_BASE_URL"].filter(key => !env[key]);
    if (missing.length) throw new Error(`Invalid environment: ${missing.join(", ")} required for media uploads`);
    for (const key of ["MEDIA_S3_ENDPOINT", "MEDIA_PUBLIC_BASE_URL"]) {
      const url = new URL(String(env[key]));
      if (url.username || url.password || url.search || url.hash || (env.NODE_ENV === "production" && url.protocol !== "https:"))
        throw new Error(`Invalid environment: ${key} must use a safe media URL`);
    }
  }
  if (keys === userKeys && env.MEDIA_ALLOWED_ORIGINS) {
    for (const origin of String(env.MEDIA_ALLOWED_ORIGINS).split(",").map(value => value.trim())) {
      let url: URL;
      try { url = new URL(origin); } catch { throw new Error("Invalid environment: MEDIA_ALLOWED_ORIGINS must contain HTTPS origins"); }
      if (url.protocol !== "https:" || url.origin !== origin) throw new Error("Invalid environment: MEDIA_ALLOWED_ORIGINS must contain HTTPS origins");
    }
  }
  if (env.NODE_ENV !== "test" && !env.INTERNAL_SERVICE_TOKEN)
    throw new Error("Invalid environment: INTERNAL_SERVICE_TOKEN is required");
  if (
    keys === userKeys &&
    env.NODE_ENV !== "test" &&
    env.DISCOVERY_ENABLED === "true"
  ) {
    const missing = ["NEO4J_HTTP_URL", "NEO4J_PASSWORD"].filter(
      (key) => !env[key],
    );
    if (missing.length)
      throw new Error(
        `Invalid environment: ${missing.join(", ")} required for enabled discovery`,
      );
  }
  if (keys === gatewayKeys) {
    const origins = String(env.CORS_ORIGINS)
      .split(",")
      .map((origin) => origin.trim());
    if (
      origins.some(
        (origin) =>
          !origin || origin === "*" || !/^https?:\/\/[^/]+$/.test(origin),
      )
    ) {
      throw new Error(
        "Invalid environment: CORS_ORIGINS must contain explicit HTTP(S) origins",
      );
    }
  }

  if (keyRequirement === "none") return env;
  const privatePem =
    keyRequirement === "pair"
      ? loadKey(env, "JWT_PRIVATE_KEY", true, serviceDirectory)
      : "";
  const publicPem = loadKey(env, "JWT_PUBLIC_KEY", true, serviceDirectory);
  try {
    const publicKey = createPublicKey(publicPem);
    if (publicKey.asymmetricKeyType !== "rsa")
      throw new Error("RS256 requires an RSA public key");
    if (privatePem) {
      const privateKey = createPrivateKey(privatePem);
      if (privateKey.asymmetricKeyType !== "rsa")
        throw new Error("RS256 requires an RSA private key");
      const derived = createPublicKey(privateKey).export({
        type: "spki",
        format: "pem",
      });
      const supplied = publicKey.export({ type: "spki", format: "pem" });
      if (derived !== supplied)
        throw new Error("public key does not match private key");
    }
  } catch {
    throw new Error(
      "Invalid environment: JWT public key is invalid or does not match the private key",
    );
  }
  if (keyRequirement === "pair") env.JWT_PRIVATE_KEY = privatePem;
  env.JWT_PUBLIC_KEY = publicPem;
  return env;
}

function loadKey(
  env: Record<string, string | number>,
  name: "JWT_PRIVATE_KEY" | "JWT_PUBLIC_KEY",
  required: boolean,
  serviceDirectory: string,
): string {
  const inline = String(env[name] ?? "").replace(/\\n/g, "\n");
  const path = String(env[`${name}_PATH`] ?? "");
  if (inline && path)
    throw new Error(
      `Invalid environment: set exactly one of ${name} and ${name}_PATH`,
    );
  if (!inline && !path) {
    if (required)
      throw new Error(`Invalid environment: set ${name} or ${name}_PATH`);
    return "";
  }
  try {
    return inline || readFileSync(resolve(serviceDirectory, path), "utf8");
  } catch {
    throw new Error(`Invalid environment: cannot read ${name}_PATH`);
  }
}
