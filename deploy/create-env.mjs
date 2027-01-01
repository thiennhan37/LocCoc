// Tạo cấu hình và khóa riêng cho máy chủ, chạy trên máy cá nhân:
//   node deploy/create-env.mjs <ten-mien> <email>
//   ví dụ: node deploy/create-env.mjs loccoc.duckdns.org ban@gmail.com
//
// Mọi mật khẩu, token và khóa JWT đều được sinh mới, không dùng lại giá trị ở máy cá nhân.
// Chỉ chép khóa của dịch vụ bên ngoài (Brevo, Google, Firebase) từ cấu hình đang có.
// Kết quả nằm trong deploy/.env và deploy/secrets/, cả hai đều bị Git bỏ qua.
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { generateKeyPairSync, randomBytes } from 'node:crypto';
import { parseEnv } from 'node:util';

const at = (path) => new URL(`../${path}`, import.meta.url);
const readEnv = (path) => (existsSync(at(path)) ? parseEnv(readFileSync(at(path), 'utf8')) : {});
const secret = () => randomBytes(32).toString('hex');

function fail(message) {
  console.error(message);
  process.exit(1);
}

const [domain = '', email = ''] = process.argv.slice(2);
if (!/^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$/.test(domain)) {
  fail('Tên miền không hợp lệ. Ví dụ: node deploy/create-env.mjs loccoc.duckdns.org ban@gmail.com');
}
if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) fail('Hãy nhập email để nhận thông báo về chứng chỉ HTTPS.');
if (existsSync(at('deploy/.env'))) {
  // Sinh lại sẽ làm mật khẩu không còn khớp với database đã tạo trên máy chủ.
  fail('deploy/.env đã tồn tại. Hãy sửa trực tiếp file đó; chỉ xóa nếu chưa từng deploy.');
}

const external = { ...readEnv('.env'), ...readEnv('notification-service/.env') };
const firebase = existsSync(at('secrets'))
  ? readdirSync(at('secrets')).find((name) => name.endsWith('.json'))
  : undefined;

mkdirSync(at('deploy/secrets'), { recursive: true });
const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 3072,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});
writeFileSync(at('deploy/secrets/jwt-private.pem'), privateKey, { mode: 0o600 });
writeFileSync(at('deploy/secrets/jwt-public.pem'), publicKey);
if (firebase) copyFileSync(at(`secrets/${firebase}`), at('deploy/secrets/firebase.json'));
else writeFileSync(at('deploy/secrets/firebase.json'), '{}\n');

const values = {
  DOMAIN: domain,
  ACME_EMAIL: email,
  JWT_KID: `loccoc-prod-${randomBytes(4).toString('hex')}`,
  INTERNAL_SERVICE_TOKEN: secret(),
  OTP_EVENT_SECRET: secret(),
  NOTIFICATION_CURSOR_SECRET: secret(),
  AI_SERVICE_TOKEN: secret(),
  AI_ACTOR_SECRET: secret(),
  POSTGRES_ADMIN_PASSWORD: secret(),
  AUTH_DB_PASSWORD: secret(),
  USER_DB_PASSWORD: secret(),
  CHAT_DB_PASSWORD: secret(),
  NOTIFICATION_DB_PASSWORD: secret(),
  POST_DB_PASSWORD: secret(),
  NEO4J_PASSWORD: secret(),
  S3_ACCESS_KEY: randomBytes(12).toString('hex'),
  S3_SECRET_KEY: secret(),
  GOOGLE_CLIENT_IDS: external.GOOGLE_CLIENT_IDS ?? '',
  BREVO_MAIL_API_KEY: external.BREVO_MAIL_API_KEY ?? '',
  BREVO_SENDER_EMAIL: external.BREVO_SENDER_EMAIL ?? '',
  FCM_ENABLED: String(Boolean(firebase)),
};
const quote = (value) => `'${value.replaceAll("'", "\\'")}'`;
const lines = Object.entries(values).map(([key, value]) => `${key}=${quote(value)}`);
writeFileSync(
  at('deploy/.env'),
  `# Cấu hình máy chủ, sinh bởi deploy/create-env.mjs. Không đưa lên Git.
${lines.join('\n')}

# Tính năng tùy chọn, xem deploy/README.md trước khi bật.
COMPOSE_PROFILES=
DISCOVERY_ENABLED=false
SEMANTIC_SEARCH_ENABLED=false
IMAGE_DESCRIPTION_ENABLED=false
IMAGE_ENHANCEMENT_ENABLED=false
`,
  { mode: 0o600 },
);
console.log('Đã tạo deploy/.env và deploy/secrets/ với toàn bộ khóa mới.');
if (!values.BREVO_MAIL_API_KEY) console.log('Lưu ý: chưa có BREVO_MAIL_API_KEY nên người dùng mới sẽ không nhận được mã OTP.');
if (!firebase) console.log('Lưu ý: không tìm thấy khóa Firebase nên thông báo đẩy đang tắt.');
