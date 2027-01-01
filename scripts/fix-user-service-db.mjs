// Sửa kết nối database của user-service ở máy local: node scripts/fix-user-service-db.mjs
//
// Không cần nhớ mật khẩu cũ: script lấy giá trị trong .env ở thư mục gốc, đặt lại cho tài khoản
// user_service bên trong container PostgreSQL, rồi ghi cùng giá trị đó vào user-service/.env.
// Dữ liệu trong database không bị thay đổi.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { parseEnv } from 'node:util';

const { Client } = createRequire(new URL('../user-service/package.json', import.meta.url))('pg');

const ROLE = 'user_service';
const rootFile = new URL('../.env', import.meta.url);
const userFile = new URL('../user-service/.env', import.meta.url);

function docker(args, input) {
  const result = spawnSync('docker', args, { input, encoding: 'utf8', windowsHide: true });
  if (result.error) throw new Error('Không chạy được lệnh docker. Hãy mở Docker Desktop.');
  if (result.status !== 0) throw new Error(`Docker báo lỗi: ${result.stderr.trim()}`);
  return result.stdout.trim();
}

/** Bên trong container, tài khoản postgres đăng nhập được mà không cần mật khẩu. */
function resetPassword(port, password) {
  const container = docker(['ps', '--filter', `publish=${port}`, '--format', '{{.Names}}']).split(/\s+/)[0];
  if (!container) {
    throw new Error(`Không có database nào chạy ở cổng ${port}. Hãy chạy: docker compose up -d db redis`);
  }
  const literal = password.replaceAll("'", "''");
  docker(
    ['exec', '-i', container, 'psql', '-q', '-v', 'ON_ERROR_STOP=1', '-U', 'postgres', '-d', 'postgres'],
    `SET standard_conforming_strings = on;\nALTER ROLE ${ROLE} WITH LOGIN PASSWORD '${literal}';\n`,
  );
  console.log(`Đã đặt lại mật khẩu của ${ROLE} trong container ${container}.`);
}

async function checkLogin(port, database, password) {
  const client = new Client({ host: '127.0.0.1', port, user: ROLE, password, database });
  try {
    await client.connect();
    await client.query('SELECT 1');
  } finally {
    await client.end().catch(() => {});
  }
  console.log(`Đăng nhập thử vào database "${database}" thành công.`);
}

/** Thay hoặc thêm từng dòng, giữ nguyên phần còn lại; bản cũ được lưu ở user-service/.env.backup.local. */
function saveSettings(settings) {
  copyFileSync(userFile, new URL('../user-service/.env.backup.local', import.meta.url));
  const original = readFileSync(userFile, 'utf8');
  const eol = original.includes('\r\n') ? '\r\n' : '\n';
  const lines = original.split(/\r?\n/);
  while (lines.length && !lines.at(-1).trim()) lines.pop();
  for (const [key, value] of Object.entries(settings)) {
    const line = `${key}=${JSON.stringify(value)}`;
    const index = lines.findIndex((text) => new RegExp(`^\\s*${key}\\s*=`).test(text));
    if (index < 0) lines.push(line);
    else lines[index] = line;
  }
  writeFileSync(userFile, lines.join(eol) + eol);
}

async function main() {
  const root = parseEnv(readFileSync(rootFile, 'utf8'));
  const password = root.USER_DB_PASSWORD;
  if (!password) throw new Error('.env ở thư mục gốc chưa có USER_DB_PASSWORD.');
  const port = Number(root.POSTGRES_HOST_PORT || 5433);
  const database = root.USER_DB_NAME || 'users';

  resetPassword(port, password);
  await checkLogin(port, database, password);
  saveSettings({
    DB_HOST: '127.0.0.1',
    DB_PORT: String(port),
    USER_DB_NAME: database,
    USER_DB_USER: ROLE,
    USER_DB_PASSWORD: password,
    ...(root.NEO4J_PASSWORD ? { NEO4J_PASSWORD: root.NEO4J_PASSWORD } : {}),
  });
  console.log('Đã cập nhật user-service/.env (bản cũ: user-service/.env.backup.local).');
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
