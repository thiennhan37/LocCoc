// Bật tải ảnh đại diện/ảnh bìa ở máy local: node scripts/setup-profile-media.mjs
//
// 1. Tìm khóa S3 có sẵn trong các file .env mà kho ảnh (cổng 9000) chấp nhận.
// 2. Tạo bucket, chỉ cho phép xem ảnh công khai (configure-profile-media.mjs).
// 3. Thêm các dòng MEDIA_* còn thiếu vào user-service/.env; không sửa dòng đã có giá trị.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { parseEnv } from 'node:util';

const require = createRequire(new URL('../user-service/package.json', import.meta.url));
const { S3Client, ListBucketsCommand } = require('@aws-sdk/client-s3');

const fromRoot = (path) => new URL(`../${path}`, import.meta.url);
const readEnv = (path) =>
  existsSync(fromRoot(path)) ? parseEnv(readFileSync(fromRoot(path), 'utf8')) : {};

const USER_ENV = 'user-service/.env';
const KEY_FILES = [USER_ENV, '.env', '.env.post-media.local'];
const current = readEnv(USER_ENV);
const endpoint = current.MEDIA_S3_ENDPOINT || 'http://127.0.0.1:9000';
const bucket = current.MEDIA_S3_BUCKET || 'loccoc-media';

/** 'ok' | 'rejected'; báo lỗi nếu không kết nối được tới kho ảnh. */
async function checkKeys(accessKeyId, secretAccessKey) {
  const client = new S3Client({
    endpoint,
    region: 'us-east-1',
    forcePathStyle: true,
    maxAttempts: 1,
    credentials: { accessKeyId, secretAccessKey },
  });
  try {
    await client.send(new ListBucketsCommand({}), { abortSignal: AbortSignal.timeout(10_000) });
    return 'ok';
  } catch (error) {
    if (error.$metadata?.httpStatusCode) return 'rejected';
    throw new Error(
      `Không kết nối được ${endpoint}. Hãy chạy: docker compose --profile media up -d media-store`,
    );
  } finally {
    client.destroy();
  }
}

async function findKeys() {
  for (const file of KEY_FILES) {
    const { MEDIA_S3_ACCESS_KEY: access, MEDIA_S3_SECRET_KEY: secret } = readEnv(file);
    if (access && secret && (await checkKeys(access, secret)) === 'ok') {
      console.log(`Dùng khóa S3 trong ${file}.`);
      return { access, secret };
    }
  }
  throw new Error(`Không có khóa MEDIA_S3_* nào được kho ảnh chấp nhận (đã thử: ${KEY_FILES.join(', ')}).`);
}

/** Thay dòng đang trống hoặc thêm dòng mới, giữ nguyên phần còn lại của file. */
function saveSettings(settings) {
  const original = readFileSync(fromRoot(USER_ENV), 'utf8');
  const eol = original.includes('\r\n') ? '\r\n' : '\n';
  const lines = original.split(/\r?\n/);
  while (lines.length && !lines.at(-1).trim()) lines.pop();
  for (const [key, value] of Object.entries(settings)) {
    const line = `${key}=${JSON.stringify(value)}`;
    const index = lines.findIndex((text) => new RegExp(`^\\s*${key}\\s*=`).test(text));
    if (index < 0) lines.push(line);
    else lines[index] = line;
  }
  writeFileSync(fromRoot(USER_ENV), lines.join(eol) + eol);
}

async function main() {
  const { access, secret } = await findKeys();
  const settings = {
    MEDIA_ENABLED: 'true',
    MEDIA_S3_ENDPOINT: endpoint,
    MEDIA_S3_REGION: current.MEDIA_S3_REGION || 'us-east-1',
    MEDIA_S3_BUCKET: bucket,
    MEDIA_S3_ACCESS_KEY: access,
    MEDIA_S3_SECRET_KEY: secret,
    MEDIA_PUBLIC_BASE_URL: current.MEDIA_PUBLIC_BASE_URL || `${endpoint}/${bucket}`,
  };
  const provision = spawnSync(
    process.execPath,
    [fileURLToPath(fromRoot('scripts/configure-profile-media.mjs'))],
    { env: { ...process.env, ...settings }, stdio: 'inherit' },
  );
  if (provision.status !== 0) throw new Error('Chưa tạo được bucket, user-service/.env được giữ nguyên.');
  saveSettings(settings);
  console.log('Đã bật tải ảnh trong user-service/.env. Hãy khởi động lại user-service.');
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
