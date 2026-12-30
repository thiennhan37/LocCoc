// Run only after the additional provider allowance has been approved.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { once } from 'node:events';
import { closeSync, openSync } from 'node:fs';
import { createRequire } from 'node:module';
import { createServer } from 'node:net';
import { resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { postAiEnvironment } from '../../scripts/lib/post-ai-config.mjs';

const root = resolve(import.meta.dirname, '../..');
const logDir = resolve(root, 'logs/pixel-search');
const args = new Map(process.argv.slice(2).map(option => option.split('=')));
const approved = Number(args.get('--approved-extra'));
assert.ok(Number.isInteger(approved) && approved > 0 && approved <= 6);
const docker = argv => execFileSync('docker', argv, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const day = new Date().toISOString().slice(0, 10).replaceAll('-', '');
const redisKey = 'moments:gemini:day:' + day;
const reservations = () => Number(docker(['exec', 'loccoc-redis-1', 'redis-cli', 'GET', redisKey]));
const initial = reservations();
assert.equal(initial, 100, 'The regular runtime must already be at its daily cap');
const owner = docker(['exec', 'loccoc-db-1', 'psql', '-U', 'postgres', '-d', 'accounts', '-Atc',
  "SELECT id FROM accounts WHERE email='snap_demo_044@example.test'"]);
assert.match(owner, /^[0-9a-f-]{36}$/);
const children = [];
let gateway;

async function freePort() {
  const server = createServer();
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const port = server.address().port;
  await new Promise(resolve => server.close(resolve));
  return port;
}

function start(name, executable, parameters, cwd, env) {
  const log = openSync(resolve(logDir, 'demo-044-' + name + '.log'), 'w');
  try {
    const child = spawn(executable, parameters, { cwd, env, stdio: ['ignore', log, log], windowsHide: true });
    children.push(child);
    return child;
  } finally {
    closeSync(log);
  }
}

async function waitFor(url, status, child) {
  for (let i = 0; i < 100 && child.exitCode === null; i++) {
    try { if ((await fetch(url, { signal: AbortSignal.timeout(1000) })).status === status) return; }
    catch { /* Service is still starting. */ }
    await delay(500);
  }
  throw new Error('Isolated service did not become ready at ' + url);
}

try {
  const aiPort = await freePort();
  const aiOrigin = 'http://127.0.0.1:' + aiPort;
  const ai = start('ai', resolve(root, 'ai-service/.venv/Scripts/python.exe'),
    ['-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', String(aiPort), '--no-access-log'],
    resolve(root, 'ai-service'), {
      ...process.env, GEMINI_DAILY_REQUEST_CAP_OVERRIDE: String(initial + approved),
      GEMINI_DAILY_REQUEST_CAP_OVERRIDE_UNTIL: new Date(Date.now() + 5 * 60_000).toISOString(),
      IMAGE_DESCRIPTION_ENABLED: 'false',
    });
  await waitFor(aiOrigin + '/health/live', 200, ai);

  const postPort = await freePort();
  const postOrigin = 'http://127.0.0.1:' + postPort;
  const jar = process.env.MOMENT_PILOT_JAR ?? resolve(root, 'post-service/target/image-evaluation/post-service-0.0.1-SNAPSHOT.jar');
  const post = start('post', 'java', ['-jar', jar, '--server.address=127.0.0.1'], resolve(root, 'post-service'), {
    ...postAiEnvironment(root), POST_PORT: String(postPort), POST_AI_SERVICE_URL: aiOrigin,
    POST_DB_URL: 'jdbc:postgresql://127.0.0.1:5433/pixel_image_search_eval', POST_DB_DDL_AUTO: 'validate',
    POST_WORKER_ENABLED: 'false', POST_ACCOUNT_EVENTS_ENABLED: 'false', SEARCH_DESCRIPTION_WEIGHT: '0',
    SEARCH_EVALUATION_OWNER: owner, USER_SERVICE_URL: 'http://127.0.0.1:8081',
  });
  await waitFor(postOrigin + '/moments', 401, post);

  const require = createRequire(resolve(root, 'api-gateway/package.json'));
  require('reflect-metadata');
  const { Test } = require('@nestjs/testing');
  const { ConfigService } = require('@nestjs/config');
  const load = name => import(pathToFileURL(resolve(root, 'api-gateway/dist/' + name + '.js')));
  const { ServiceProxyController } = await load('service-proxy.controller');
  const { configureGateway } = await load('bootstrap');
  const config = {
    POST_SERVICE_URL: postOrigin, USER_SERVICE_URL: 'http://127.0.0.1:8081',
    AUTH_SERVICE_URL: 'http://127.0.0.1:8000', CORS_ORIGINS: 'https://fixture.test',
  };
  const module = await Test.createTestingModule({ controllers: [ServiceProxyController], providers: [
    { provide: ConfigService, useValue: { get: key => config[key], getOrThrow: key => config[key] } },
  ] }).compile();
  gateway = module.createNestApplication({ logger: false });
  configureGateway(gateway);
  await gateway.listen(0, '127.0.0.1');

  const child = spawn(process.execPath, ['evaluation/image_search/check-live-queries.mjs', '--strict-live'], {
    cwd: root, env: { ...process.env, LOCAL_MOMENT_EVAL_ORIGIN: await gateway.getUrl() },
    stdio: 'inherit', windowsHide: true,
  });
  const [code] = await once(child, 'exit');
  assert.equal(code, 0);
  const spent = reservations() - initial;
  assert.ok(spent >= 0 && spent <= approved);
  console.log(JSON.stringify({ initialReservations: initial, additionalReservations: spent, confirmedCap: initial + approved }));
} finally {
  if (gateway) await gateway.close();
  for (const child of children.reverse()) {
    if (child.exitCode !== null || child.signalCode !== null || !child.pid) continue;
    if (process.platform === 'win32') {
      const termination = await new Promise(resolve => {
        const stop = spawn('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore', windowsHide: true });
        stop.once('exit', resolve);
        stop.once('error', () => resolve(-1));
      });
      if (termination !== 0 && child.exitCode === null) child.kill();
    } else {
      child.kill();
    }
  }
}
