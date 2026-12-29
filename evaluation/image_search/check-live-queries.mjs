import assert from 'node:assert/strict';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const root = resolve(import.meta.dirname, '../..');
const reportDir = resolve(root, 'logs/pixel-search');
const fixtures = JSON.parse(readFileSync(resolve(root, '.codex-output/b2-snap-local-login.json'), 'utf8').replace(/^\uFEFF/, ''));
const account = fixtures.find(row => row.email === 'snap_demo_044@example.test');
assert.ok(account, 'Missing local test login');
const origin = new URL(process.env.LOCAL_MOMENT_EVAL_ORIGIN ?? 'http://127.0.0.1:8080');
assert.equal(origin.hostname, '127.0.0.1', 'The test account is local only');
const strictOnly = process.argv.includes('--strict-live');
const quotaTest = process.argv.includes('--verify-quota');
const startTime = new Date().toISOString();
const queries = ['food', 'đồ ăn', 'bike'];

async function call(path, { token, body } = {}) {
  const start = performance.now();
  const response = await fetch(origin.origin + path, {
    method: body ? 'POST' : 'GET',
    headers: {
      ...(token ? { authorization: 'Bearer ' + token } : {}),
      ...(body ? { 'content-type': 'application/json' } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(17500),
  });
  return { http: response.status, ms: Math.round(performance.now() - start), data: await response.json() };
}

const login = await call('/auth/login', { body: { email: account.email, password: account.password } });
assert.equal(login.http, 200);
const token = login.data.accessToken ?? login.data.tokens?.accessToken;
assert.ok(token, 'Missing test access token');
const gallery = await call('/moments?limit=20', { token });
assert.equal(gallery.http, 200);
const asset = item => ({
  id: item.id, caption: item.caption, tags: item.tags,
  place: item.place, albumId: item.albumId, indexStatus: item.indexStatus,
});
const results = [];
for (const query of queries) {
  if (strictOnly && results.length) await delay(32000);
  for (const requireSemantic of strictOnly ? [true] : [false, true]) {
    const { http, ms, data } = await call('/moments/search', {
      token, body: { query, limit: 50, ...(requireSemantic ? { requireSemantic } : {}) },
    });
    results.push({
      query, requireSemantic, http, ms, mode: data.mode, semanticStatus: data.semanticStatus,
      reason: data.reason, errorCode: data.code ?? data.error, requestId: data.requestId,
      items: data.items?.map(asset),
    });
  }
}
const report = { startedAt: startTime, email: account.email, gallery: gallery.data.items.map(asset), results };
mkdirSync(reportDir, { recursive: true });
const file = resolve(reportDir, quotaTest ? 'demo-044-queries-quota-test.json' :
  strictOnly ? 'demo-044-queries-live.json' : 'demo-044-queries.json');
writeFileSync(file, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({
  count: report.gallery.length,
  results: results.map(({ query, requireSemantic, http, mode, semanticStatus, reason, errorCode, items }) => (
    { query, requireSemantic, http, mode, semanticStatus, reason, errorCode, count: items?.length }
  )),
}, null, 2));
