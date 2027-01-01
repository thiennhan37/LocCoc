import { expect } from 'vitest';
import type { DiscoveryRuntime } from '../src/discovery/discovery.runtime.js';
import { distribution } from './discovery-measurements.js';
import type { SnapSocialFixture } from './discovery-snap-scenario.js';

export interface LivePage {
  state: string;
  data: { id: string; mutual?: { state: string; count: number; data: { id: string }[] } }[];
}
type Variant = 'B0' | 'B2';
type Service = {
  runtime: DiscoveryRuntime;
  select: () => void;
};
const variants: Variant[] = ['B0', 'B2'];

// Switch the Gateway upstream only between fully drained batches. Both real
// UserService listeners share one auth authority, projection and test network.
export async function measurePaired(
  fixture: SnapSocialFixture,
  services: Record<Variant, Service>,
  read: (actor: string, limit: number) => Promise<LivePage>,
) {
  const actors = [fixture.viewerId, ...fixture.users.map(u => u.id).filter(id => id !== fixture.viewerId)].slice(0, 50);
  expect(new Set(actors).size).toBe(50);
  const adj = new Map(fixture.users.map(u => [u.id, new Set<string>()]));
  for (const [a, b] of fixture.friendships) {
    adj.get(a)!.add(b);
    adj.get(b)!.add(a);
  }
  const tick = async () => {
    for (const variant of variants) await services[variant].runtime.tick();
  };
  const ranked = { B0: new Map<string, string[]>(), B2: new Map<string, string[]>() };
  const publish = { B0: [] as number[], B2: [] as number[] };
  for (const [index, id] of actors.entries()) {
    if (index % 5 === 0) await tick();
    for (const variant of index % 2 ? [...variants].reverse() : variants) {
      const runtime = services[variant].runtime;
      const start = performance.now();
      const status = await runtime.compute(id);
      publish[variant].push(performance.now() - start);
      expect(status).toBe('published');
      const cache = await runtime.cache(id);
      expect(cache).not.toBeNull();
      const ids = cache!.ids;
      expect(ids.length).toBeGreaterThan(0);
      expect(ids.every(other => adj.has(other) && other !== id && !adj.get(id)!.has(other))).toBe(true);
      if (id === fixture.viewerId) expect(ids).toEqual(variant === 'B0' ? fixture.b0Ranking : fixture.b2Ranking);
      ranked[variant].set(id, ids);
    }
  }
  const validate = (variant: Variant, actor: string, limit: number, page: LivePage) => {
    const expected = ranked[variant].get(actor)!.slice(0, limit);
    if (page.state !== 'ready' || page.data.length !== expected.length) throw new Error('Unexpected page');
    for (const [i, row] of page.data.entries()) {
      const bridges = [...adj.get(actor)!].filter(id => adj.get(row.id)?.has(id)).sort();
      if (row.id !== expected[i] || row.mutual?.state !== 'available' ||
          row.mutual.count !== bridges.length ||
          JSON.stringify(row.mutual.data.map(m => m.id)) !== JSON.stringify(bridges.slice(0, 3)))
        throw new Error('Ranking or mutual evidence differs from fixture');
    }
  };
  const measurements = [];
  for (const [width, size, rounds] of [[1,10,200], [1,20,200], [10,20,20], [25,20,8], [50,20,4]] as const) {
    const samples = { B0: [] as number[], B2: [] as number[] };
    const wall = { B0: 0, B2: 0 };
    const warmups = width === 1 ? 10 : 1;
    for (let round = -warmups; round < rounds; round++) {
      if (width > 1 || round % 10 === 0) await tick();
      const viewers = Array.from({ length: width }, (_, i) =>
        actors[width === 1 ? 0 : (Math.max(0, round) * width + i) % actors.length]!);
      for (const variant of round % 2 ? [...variants].reverse() : variants) {
        services[variant].select();
        const start = performance.now();
        const results = await Promise.all(viewers.map(async actor => {
          const t = performance.now();
          const page = await read(actor, size);
          return { actor, page, elapsed: performance.now() - t };
        }));
        const elapsed = performance.now() - start;
        for (const result of results) validate(variant, result.actor, size, result.page);
        if (round >= 0) {
          wall[variant] += elapsed;
          samples[variant].push(...results.map(r => r.elapsed));
        }
      }
    }
    for (const variant of variants) {
      const values = samples[variant];
      measurements.push({
        variant, concurrency: width, distinctViewers: width === 1 ? 1 : actors.length,
        limit: size, warmupWaves: warmups, rounds, ...distribution(values, rounds * width),
        p99_ms: [...values].sort((a, b) => a-b)[Math.ceil(values.length * 0.99) - 1],
        active_rps: values.length * 1000 / wall[variant], active_ms: wall[variant],
        samples_ms: values,
      });
    }
  }
  await tick();
  return {
    order: 'AB/BA alternating; one gateway; active RPS excludes ticks and validation',
    publish: { B0: distribution(publish.B0, 50), B2: distribution(publish.B2, 50) },
    measurements,
  };
}
