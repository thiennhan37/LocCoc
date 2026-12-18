import 'reflect-metadata';
import { createReadStream } from 'node:fs';
import { readFile, writeFile } from 'node:fs/promises';
import { createInterface } from 'node:readline';
import { randomUUID } from 'node:crypto';
import { ConfigService } from '@nestjs/config';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import {
  GraphClient,
  RECOMMENDATION_ALGORITHMS,
  type GraphCandidate,
  type RecommendationAlgorithm,
} from '../src/discovery/graph.client.js';
import { distribution } from './discovery-measurements.js';

const url = process.env.DISCOVERY_TEST_NEO4J_URL;
const password = process.env.DISCOVERY_TEST_NEO4J_PASSWORD;
const fixturePath = process.env.DISCOVERY_TEST_AA_DATA;
const perfPath = process.env.DISCOVERY_TEST_AA_GRAPH_PERF;
const viewerPath = process.env.DISCOVERY_TEST_ALL_VIEWERS;
const recheck = process.env.DISCOVERY_TEST_AA_COLD_RECHECK === 'true';
const config = new ConfigService({ NEO4J_HTTP_URL: url, NEO4J_PASSWORD: password });

interface Fixture {
  name?: string;
  edges_sha256?: string;
  workload_sizes?: Record<string, { degree: number; near_count: number }>;
  nodes: string[];
  edges: [string, string][];
  cases: { viewer: string; rankings: Record<RecommendationAlgorithm, GraphCandidate[]> }[];
  workloads: Record<string, string>;
}

interface QueryTiming {
  statement: string;
  params: Record<string, unknown>;
  elapsed: number;
  stage: 'two' | 'three';
  passed: boolean;
}

interface ViewerExpectation {
  viewer: number;
  cn: number[];
  counts: number[];
  aa: number[];
  scores: number[];
  far: number[];
  paths: number[];
}

class MeasuredGraph extends GraphClient {
  calls: QueryTiming[] = [];

  override async query<T extends object>(statement: string, params: Record<string, unknown> = {}) {
    const start = performance.now();
    let passed = false;
    try {
      const rows = await super.query<T>(statement, params);
      passed = true;
      return rows;
    } finally {
      this.calls.push({ statement, params, elapsed: performance.now() - start,
        stage: 'excluded' in params ? 'three' : 'two', passed });
    }
  }
}

async function seed(graph: GraphClient, nodes: string[], edges: [string, string][]) {
  await graph.query(
    `UNWIND $ids AS id CREATE (:User {id:id,status:'active',username:id,
       recommendable:true,mutualVisibility:true})`, { ids: nodes },
  );
  for (let i = 0; i < edges.length; i += 500) {
    await graph.query(
      `UNWIND $edges AS edge MATCH (a:User {id:edge[0]}),(b:User {id:edge[1]})
       CREATE (a)-[:FRIEND]->(b)`, { edges: edges.slice(i, i + 500) },
    );
  }
}

async function explain(query: QueryTiming) {
  const response = await fetch(new URL('/db/neo4j/tx/commit', url), {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      authorization: 'Basic ' + Buffer.from('neo4j:' + password).toString('base64'),
    },
    signal: AbortSignal.timeout(5000),
    body: JSON.stringify({ statements: [{
      statement: 'EXPLAIN ' + query.statement,
      parameters: query.params,
    }] }),
  });
  const body = await response.json();
  if (!response.ok || body.errors?.length || !body.results?.[0]?.plan)
    throw new Error('EXPLAIN failed');
  return body.results[0].plan as unknown;
}

describe.skipIf(!url || !fixturePath)('Adamic–Adar on isolated Neo4j', () => {
  const graph = new GraphClient(config);
  let fixture: Fixture;

  beforeAll(async () => {
    fixture = JSON.parse(await readFile(fixturePath!, 'utf8')) as Fixture;
    await graph.initialize();
    await seed(graph, fixture.nodes, fixture.edges);
  }, 120000);

  afterAll(async () => {
    if (!fixture) return;
    for (let i = 0; i < fixture.nodes.length; i += 500) {
      await graph.query('MATCH (u:User) WHERE u.id IN $ids DETACH DELETE u',
        { ids: fixture.nodes.slice(i, i + 500) });
    }
  }, 120000);

  it('matches NumPy candidates, full order, distances and scores for B0/B2/B3', async () => {
    for (const test of fixture.cases) {
      for (const algorithm of RECOMMENDATION_ALGORITHMS) {
        const workload = Object.keys(fixture.workloads).find((key) => fixture.workloads[key] === test.viewer);
        const actual = await graph.candidates(test.viewer, undefined, algorithm).catch((cause: unknown) => {
          const context = `Neo4j candidate query for ${algorithm}, viewer ${workload ?? test.viewer}`;
          throw new Error(`${context}: ${cause instanceof Error ? cause.message : String(cause)}`, { cause });
        });
        const expected = test.rankings[algorithm];
        expect(actual.map(({ id, distance }) => [id, distance])).toEqual(
          expected.map(({ id, distance }) => [id, distance]),
        );
        expect(new Set(actual.map(({ id }) => id)).size).toBe(actual.length);
        for (const [index, row] of actual.entries()) {
          expect(Math.abs(row.score - expected[index]!.score)).toBeLessThanOrEqual(1e-10);
        }
      }
    }
  }, 60000);

  it.skipIf(!viewerPath)('checks every viewer against streamed B0 and B2 rankings', async () => {
    const lines = createInterface({ input: createReadStream(viewerPath!), crlfDelay: Infinity });
    let viewers = 0;
    let compared = 0;
    let maxError = 0;
    const check = async (row: ViewerExpectation) => {
      for (const algorithm of ['cn_v1', 'aa_pool_v1'] as const) {
        const [near, scores] = algorithm === 'cn_v1' ? [row.cn, row.counts] : [row.aa, row.scores];
        const actual = await graph.candidates(fixture.nodes[row.viewer]!, undefined, algorithm);
        if (actual.length !== near.length + row.far.length)
          throw new Error(`Wrong size for ${algorithm} at viewer ${row.viewer}`);
        for (const [i, item] of actual.entries()) {
          const isNear = i < near.length;
          const peer = isNear ? near[i]! : row.far[i - near.length]!;
          const score = isNear ? scores[i]! : row.paths[i - near.length]!;
          const error = Math.abs(item.score - score);
          if (item.id !== fixture.nodes[peer] || item.distance !== (isNear ? 2 : 3) ||
              !Number.isFinite(error) || error > 1e-10)
            throw new Error(`Mismatch for ${algorithm} at viewer ${row.viewer}, rank ${i + 1}`);
          maxError = Math.max(maxError, error);
          compared++;
        }
      }
    };
    const batch: ViewerExpectation[] = [];
    for await (const line of lines) {
      const row = JSON.parse(line) as ViewerExpectation;
      if (row.viewer !== viewers++) throw new Error('Incomplete viewer sequence');
      batch.push(row);
      if (batch.length === 3) await Promise.all(batch.splice(0).map(check));
      if (viewers % 300 === 0) console.log('Verified viewers', viewers);
    }
    await Promise.all(batch.map(check));
    expect(viewers).toBe(fixture.nodes.length);
    console.log('B0/B2 verification', { viewers, compared, maxError });
  }, 1800000);

  it('counts converging paths and filters bridges separately from targets', async () => {
    const ids = [randomUUID(), randomUUID(), randomUUID(), randomUUID(), randomUUID(),
      randomUUID(), randomUUID(), randomUUID(), randomUUID()] as const;
    const [v, a, b, c, d, target, hidden, blocked, pending] = ids;
    try {
      await seed(graph, [...ids], [[v, a], [v, b], [a, c], [b, c], [a, d],
        [c, target], [d, target], [b, hidden], [hidden, target],
        [a, blocked], [blocked, target], [c, pending], [c, d]]);
      await graph.query(`MATCH (v:User {id:$v}), (c:User {id:$c}), (h:User {id:$hidden}),
          (b:User {id:$blocked}), (p:User {id:$pending}), (t:User {id:$target})
        SET c.recommendable=false, c.username=null, h.mutualVisibility=false,
            h.recommendable=false, t.mutualVisibility=false
        CREATE (b)-[:BLOCKED]->(v), (p)-[:REQUESTED]->(v)`,
        { v, c, hidden, blocked, pending, target });
      for (const algorithm of RECOMMENDATION_ALGORITHMS) {
        const rows = await graph.candidates(v, undefined, algorithm);
        expect(rows.map((row) => row.id)).toEqual([d, target]);
        expect(rows[1]).toEqual({ id: target, distance: 3, score: 3 });
      }
    } finally {
      await graph.query('MATCH (u:User) WHERE u.id IN $ids DETACH DELETE u', { ids });
    }
  });

  it('applies projected policy and ignores duplicate friendships and self-loops in AA', async () => {
    const ids = Array.from({ length: 14 }, () => randomUUID());
    const [v, w, t, hidden, viaHidden, pendingIn, pendingOut, blockedIn, blockedOut,
      suspended, deleted, unrecommendable, privateNeighbor, inactiveNeighbor] = ids as
      [string, string, string, string, string, string, string, string, string, string,
       string, string, string, string];
    try {
      await seed(graph, ids, [[v, w], [w, v], [w, w], [w, t], [w, t], [v, hidden],
        [hidden, viaHidden], [w, pendingIn], [w, pendingOut], [w, blockedIn], [w, blockedOut],
        [w, suspended], [w, deleted], [w, unrecommendable], [w, privateNeighbor],
        [w, inactiveNeighbor]]);
      await graph.query(`MATCH (v:User {id:$v}),(w:User {id:$w}),(t:User {id:$t}),
        (h:User {id:$hidden}),(pi:User {id:$pendingIn}),(po:User {id:$pendingOut}),
        (bi:User {id:$blockedIn}),(bo:User {id:$blockedOut}),(s:User {id:$suspended}),
        (d:User {id:$deleted}),(ur:User {id:$unrecommendable}),
        (pn:User {id:$privateNeighbor}),(ina:User {id:$inactiveNeighbor})
        SET w.recommendable=false,w.username=null,t.mutualVisibility=false,h.mutualVisibility=false,
          s.status='suspended',d.status='deleted',ur.recommendable=false,
          pn.recommendable=false,pn.mutualVisibility=false,pn.username=null,ina.status=null
        CREATE (pi)-[:REQUESTED]->(v),(v)-[:REQUESTED]->(po),(bi)-[:BLOCKED]->(v),(v)-[:BLOCKED]->(bo)`,
        { v, w, t, hidden, pendingIn, pendingOut, blockedIn, blockedOut, suspended,
          deleted, unrecommendable, privateNeighbor, inactiveNeighbor });
      for (const algorithm of ['aa_pool_v1', 'aa_retrieve_v1'] as const) {
        const result = await graph.candidates(v, undefined, algorithm);
        expect(result.map(({ id }) => id)).toEqual([t]);
        expect(result[0]!.score).toBeCloseTo(1 / Math.log(8), 10);
        expect(await graph.mutualCandidates(v, [t])).toEqual({ [t]: [] });
      }
    } finally {
      await graph.query('MATCH (u:User) WHERE u.id IN $ids DETACH DELETE u', { ids });
    }
  });

  it('fills three-hop suggestions when every two-hop destination is ineligible', async () => {
    const ids = [randomUUID(), randomUUID(), randomUUID(), randomUUID()] as const;
    const [viewer, first, second, third] = ids;
    try {
      await seed(graph, [...ids], [[viewer, first], [first, second], [second, third]]);
      await graph.query('MATCH (u:User {id:$second}) SET u.recommendable=false', { second });
      for (const algorithm of RECOMMENDATION_ALGORITHMS) {
        expect(await graph.candidates(viewer, undefined, algorithm)).toEqual([
          { id: third, distance: 3, score: 1 },
        ]);
      }
    } finally {
      await graph.query('MATCH (u:User) WHERE u.id IN $ids DETACH DELETE u', { ids });
    }
  });

  it.skipIf(!perfPath)('measures warm and plan-cold Cypher workloads', async () => {
    const measured = new MeasuredGraph(config);
    const rows = [];
    const plans = [];
    for (const [workload, viewer] of Object.entries(fixture.workloads)) {
      if (recheck && workload !== 'hub' && workload !== 'above_cap') continue;
      for (const algorithm of RECOMMENDATION_ALGORITHMS) {
        for (let i = 0; i < 5; i++) await graph.candidates(viewer, undefined, algorithm).catch(() => undefined);
      }
      const conditions = recheck ? [['plan_cold', 30]] as const
        : [['warm', 100], ['plan_cold', 10]] as const;
      for (const [condition, samples] of conditions) {
        const observations = new Map(RECOMMENDATION_ALGORITHMS.map((algorithm) => [algorithm, {
          times: [] as number[], calls: [] as QueryTiming[], errors: new Map<string, number>(),
        }]));
        for (let i = 0; i < samples; i++) {
          for (const [index, recorded] of RECOMMENDATION_ALGORITHMS.entries()) {
            const algorithm = recheck ? RECOMMENDATION_ALGORITHMS[(index + i) % 3]! : recorded;
            if (condition === 'plan_cold') await graph.query('CALL db.clearQueryCaches()');
            const observation = observations.get(algorithm)!;
            measured.calls = [];
            const start = performance.now();
            try {
              await measured.candidates(viewer, undefined, algorithm);
              observation.times.push(performance.now() - start);
            } catch (error) {
              const message = error instanceof Error ? error.message : 'Unknown error';
              observation.errors.set(message, (observation.errors.get(message) ?? 0) + 1);
            }
            observation.calls.push(...measured.calls);
          }
        }
        for (const [algorithm, observation] of observations) {
          const stages = Object.fromEntries(['two', 'three'].map((stage) => {
            const calls = observation.calls.filter((call) => call.stage === stage);
            return [stage, distribution(calls.filter((call) => call.passed).map((call) => call.elapsed), calls.length)];
          }));
          rows.push({ workload, condition, algorithm, total: distribution(observation.times, samples),
            stages, errors: Object.fromEntries(observation.errors),
            ...(recheck ? { samples_ms: observation.times } : {}) });
          if (condition === 'warm') {
            for (const phase of ['two', 'three']) {
              const call = observation.calls.find((item) => item.stage === phase);
              if (call) plans.push({ workload, algorithm, phase, plan: await explain(call) });
            }
          }
        }
      }
      await writeFile(perfPath!, JSON.stringify({
        warmups_per_variant_workload: 5, concurrency: 1,
        neo4j: await graph.query('CALL dbms.components() YIELD name,versions,edition RETURN name,versions,edition'),
        fixture_nodes: fixture.nodes.length, fixture_edges: fixture.edges.length,
        fixture_name: fixture.name, edges_sha256: fixture.edges_sha256,
        workload_sizes: fixture.workload_sizes,
        rotated_algorithm_order: recheck,
        rows, plans,
      }, null, 2));
    }
  }, 720000);
});
