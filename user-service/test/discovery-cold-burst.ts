import { setTimeout as delay } from 'node:timers/promises';
import { expect } from 'vitest';
import type { LivePage } from './discovery-paired.js';
import type { SnapSocialFixture } from './discovery-snap-scenario.js';

// Mirror FriendsScreen's three retries, measured from each preceding response.
// Observe Redis independently so an exhausted client cannot hide queue delay.
export async function measureColdBurst(
  fixture: SnapSocialFixture,
  actors: string[],
  readPage: (actor: string) => Promise<LivePage>,
  readCaches: () => Promise<(string | null)[]>,
) {
  const delays = [0, 2000, 4000, 8000];
  const samples = actors.map((_, index) => ({
    actor: index, cacheObservedMs: null as number | null,
    responses: [] as { state: string; elapsedMs: number; httpMs: number }[],
  }));
  const start = performance.now();
  const elapsed = () => performance.now() - start;
  async function observeCaches() {
    while (elapsed() < 75_000) {
      const values = await readCaches();
      const observed = elapsed();
      values.forEach((value, i) => {
        if (value !== null) samples[i]!.cacheObservedMs ??= observed;
      });
      if (samples.every(s => s.cacheObservedMs !== null)) break;
      await delay(250);
    }
  }
  async function poll(actor: string, i: number) {
    const excluded = new Set([actor]);
    for (const [a, b] of fixture.friendships) {
      if (a === actor) excluded.add(b);
      if (b === actor) excluded.add(a);
    }
    for (const wait of delays) {
      if (wait) await delay(wait);
      const sent = elapsed();
      const page = await readPage(actor);
      const received = elapsed();
      samples[i]!.responses.push({ state: page.state, elapsedMs: received, httpMs: received - sent });
      if (page.state === 'ready') {
        expect(page.data.length).toBeGreaterThan(0);
        expect(page.data.every(row => !excluded.has(row.id))).toBe(true);
        break;
      }
      expect(page.state).toBe('preparing');
      expect(page.data).toEqual([]);
    }
  }
  const results = await Promise.allSettled([observeCaches(), ...actors.map(poll)]);
  for (const result of results) if (result.status === 'rejected') throw result.reason;
  return { retryDelaysMs: delays.slice(1), cachePollMs: 250, observationLimitMs: 75_000, samples };
}
