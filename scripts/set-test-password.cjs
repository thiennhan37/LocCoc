// Đặt lại mật khẩu cho tài khoản test trên database local.
// Mật khẩu cũ được băm một chiều (Argon2id) nên không thể đọc lại, chỉ có thể đặt mới.
//
//   node scripts/set-test-password.cjs                        -> liệt kê tài khoản test
//   node scripts/set-test-password.cjs chat.a@loccoc.test     -> đặt mật khẩu mới
const { execFileSync } = require('node:child_process');
const { createRequire } = require('node:module');
const path = require('node:path');
const readline = require('node:readline/promises');

const fromAuth = createRequire(path.resolve(__dirname, '../auth-service/package.json'));
const { Client } = fromAuth('pg');
const argon2 = fromAuth('argon2');

// Đuôi ".test" không bao giờ là email thật, nên script không thể đụng tới người dùng thật.
const isTestEmail = (email) => /^[^@\s]+@[^@\s]+\.test$/.test(email);

async function askPassword(email) {
  const prompt = readline.createInterface({ input: process.stdin, output: process.stdout });
  try {
    return await prompt.question(`Mật khẩu mới cho ${email} (6-128 ký tự): `);
  } finally {
    prompt.close();
  }
}

async function listAccounts(db) {
  const { rows } = await db.query(
    `SELECT email, status, password_hash IS NOT NULL AS "hasPassword" FROM accounts
     WHERE email LIKE '%.test' AND deleted_at IS NULL ORDER BY email`,
  );
  console.table(rows);
}

async function setPassword(db, email) {
  const { rows } = await db.query(
    'SELECT id, status FROM accounts WHERE email = $1 AND deleted_at IS NULL', [email],
  );
  if (!rows.length) throw new Error(`Không có tài khoản ${email} trong database.`);

  const password = await askPassword(email);
  if (password.length < 6 || password.length > 128) throw new Error('Mật khẩu phải dài 6-128 ký tự.');

  // Cùng tham số mặc định với PasswordService của auth-service.
  const hash = await argon2.hash(password, {
    type: argon2.argon2id, memoryCost: 19456, timeCost: 2, parallelism: 1,
  });
  await db.query('UPDATE accounts SET password_hash = $1, updated_at = now() WHERE id = $2', [hash, rows[0].id]);
  console.log(`Đã đặt mật khẩu mới cho ${email}.`);
  if (rows[0].status !== 'active') console.log(`Lưu ý: tài khoản đang ở trạng thái "${rows[0].status}" nên có thể chưa đăng nhập được.`);
}

async function main() {
  const email = process.argv[2]?.trim().toLowerCase();
  if (email && !isTestEmail(email)) throw new Error('Script này chỉ dùng cho email có đuôi .test.');

  const dbPassword = execFileSync(
    'docker', ['exec', 'loccoc-postgres', 'printenv', 'POSTGRES_PASSWORD'],
    { encoding: 'utf8', windowsHide: true },
  ).trim();
  const db = new Client({
    host: '127.0.0.1', port: Number(process.env.POSTGRES_HOST_PORT || 5433),
    user: 'postgres', password: dbPassword, database: 'accounts',
  });
  await db.connect();
  try {
    await (email ? setPassword(db, email) : listAccounts(db));
  } finally {
    await db.end();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
