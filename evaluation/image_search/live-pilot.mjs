// Live backend check using the private gallery of a local test account.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { parseEnv } from 'node:util';

const root = resolve(import.meta.dirname, '../..');
const read = name => JSON.parse(readFileSync(resolve(root, name), 'utf8').replace(/^\uFEFF/, ''));
const manifest = read('logs/moment-dimensions/manifest.json');
const login = read('.codex-output/b2-snap-local-login.json').find(row => row.username === 'snap_demo_044');
assert.ok(login, 'Expected the dedicated local test account');
const origin = 'http://127.0.0.1:8080';
const albumId = randomUUID();
const report = { albumId, assets: [], searches: [] };
const file = resolve(root, 'logs/pixel-search/live-pilot.json');
const save = () => writeFileSync(file, JSON.stringify(report, null, 2) + '\n');

async function call(path, { method = 'GET', token, json, image } = {}) {
  const start = performance.now();
  const response = await fetch(origin + path, {
    method,
    headers: {
      ...(token ? { Authorization: 'Bearer ' + token } : {}),
      ...(image ? { 'content-type': 'image/jpeg' } : json ? { 'content-type': 'application/json' } : {}),
    },
    body: image ?? (json ? JSON.stringify(json) : undefined),
    signal: AbortSignal.timeout(17000),
  });
  const data = await response.json();
  return { status: response.status, ms: Math.round(performance.now() - start), data };
}

function success(response, phase) {
  assert.ok(response.status < 300, phase + ' HTTP ' + response.status);
  return response.data;
}

const auth = success(await call('/auth/login', { method: 'POST', json: {
  email: login.email, password: login.password,
}}), 'Local fixture login');
const token = auth.accessToken ?? auth.tokens?.accessToken;
assert.ok(token, 'Missing access token');
const me = success(await call('/users/me', {token}), 'Verify fixture owner');
const owner = me.id;
assert.ok(owner, 'Missing fixture owner');
const settings = parseEnv(readFileSync(resolve(root, 'ai-service/.env'), 'utf8'));
const qdrant = new URL(settings.QDRANT_URL || 'http://127.0.0.1:6333');
assert.ok(['127.0.0.1','localhost'].includes(qdrant.hostname), 'Only inspect local Qdrant');

try {
  for (const label of ['bicycle_road', 'food_salad']) {
    const fixture = manifest.items.find(item => item.label === label);
    const jpeg = readFileSync(resolve(root, 'logs/moment-dimensions', fixture.file));
    const created = success(await call('/moments', {token, method:'POST', json:{albumId, caption:''}}), 'Create draft');
    const row = { label, id: created.id, bytes: jpeg.length };
    report.assets.push(row);
    save();
    const start = performance.now();
    const upload = await call('/moments/' + row.id + '/image', {token, method:'PUT', image: jpeg});
    row.uploadHttp = upload.status;
    row.uploadMs = upload.ms;
    success(upload, 'Upload original fixture JPEG');
    for (let i = 0; i < 40; i++) {
      const detail = success(await call('/moments/' + row.id, {token}), 'Check index state');
      row.indexStatus = detail.indexStatus;
      if (detail.indexStatus === 'ready' || detail.indexStatus === 'failed') break;
      await delay(1000);
    }
    row.uploadToReadyMs = Math.round(performance.now() - start);
    save();
    assert.equal(row.indexStatus, 'ready', 'Waited for Gemini index state');
    const points = await fetch(new URL('/collections/moments_gemini2_d768_v1/points/scroll', qdrant), {
      method:'POST',
      headers:{'content-type':'application/json', ...(settings.QDRANT_API_KEY ? {'api-key':settings.QDRANT_API_KEY} : {})},
      body:JSON.stringify({
        filter:{must:Object.entries({ownerId:owner,assetId:row.id,albumId,profileId:'gemini2-d768-imgv1-queryv1'})
          .map(([key,value])=>({key,match:{value}}))},limit:2,with_payload:true,with_vector:true,
      }),
      signal:AbortSignal.timeout(4000),
    });
    assert.equal(points.status, 200);
    const q = (await points.json()).result.points;
    assert.equal(q.length, 1);
    row.vector = { profile:q[0].payload.profileId, version:q[0].payload.assetVersion,
      dimension:q[0].vector.length, norm:Math.hypot(...q[0].vector) };
    assert.equal(row.vector.dimension,768);
    assert.equal(row.vector.version,1);
    assert.ok(Math.abs(row.vector.norm-1)<0.001);
    save();
  }
  for(let i=0;i<5;i++){
    const result=await call('/moments/search',{token,method:'POST',json:{query:'xe đạp',albumId,limit:10,requireSemantic:true}});
    const ranking=success(result,'Persistent live hybrid search').items.map(item=>report.assets.find(asset=>asset.id===item.id)?.label);
    report.searches.push({query:'xe đạp',status:result.status,latencyMs:result.ms,ranking,
      mode:result.data.mode,semanticStatus:result.data.semanticStatus,requestId:result.data.requestId});
    save();
  }
  console.log(JSON.stringify({indexed:report.assets.length, ranking:report.searches[0].ranking, samples:report.searches.length}));
} finally {
  save();
}
