import { setTimeout as delay } from 'node:timers/promises';
import type { Test } from 'supertest';
import type { DataSource } from 'typeorm';
import { expect } from 'vitest';
import type { DiscoveryRuntime } from '../src/discovery/discovery.runtime.js';
import { distribution } from './discovery-measurements.js';

type Role =
  | 'dismiss'
  | 'cancel'
  | 'reject'
  | 'block'
  | 'accept_unfriend'
  | 'privacy'
  | 'control';
type Method = 'get' | 'post' | 'put' | 'delete' | 'patch';
type Api = (actor: string, method: Method, path: string) => Test;

export interface SnapSocialFixture {
  seed: number;
  viewerId: string;
  users: { id: string; username: string; displayName: string }[];
  friendships: [string, string][];
  roles: Record<Role, string>;
  b0Ranking: string[];
  b2Ranking: string[];
}

interface RecommendationPage {
  state: string;
  data: { id: string; username: string; mutual?: { state: string } }[];
  nextCursor: string | null;
}

export async function verifySnapActions(
  fixture: SnapSocialFixture,
  db: DataSource,
  runtime: DiscoveryRuntime,
  api: Api,
  phases: Record<string, number[]> = {},
  beforeMutations?: () => Promise<void>,
) {
  const { viewerId: viewer, roles } = fixture;
  const alias = new Map(fixture.users.map((user) => [user.id, user.username]));
  const read = async (actor = viewer, limit = 10, cursor?: string) =>
    (
      await api(actor, 'get', 'recommendations')
        .query({ limit, ...(cursor ? { cursor } : {}) })
        .expect(200)
    ).body as RecommendationPage;
  const all = async (actor: string) => {
    const first = await read(actor, 50);
    expect(first.state).toBe('ready');
    const remaining = first.nextCursor
      ? await read(actor, 50, first.nextCursor)
      : undefined;
    return [...first.data, ...(remaining?.data ?? [])];
  };
  const settle = async () => {
    const since = Date.now() + 1;
    for (let i = 0; i < 80; i++) {
      await runtime.tick();
      if (runtime.mutualAvailable && runtime.dataAsOf >= since) return;
      await delay(100);
    }
    throw new Error('SNAP fixture projection did not catch up');
  };
  const recalculate = async (...actors: string[]) => {
    await settle();
    for (const actor of actors)
      expect(await runtime.compute(actor)).toBe('published');
  };
  const send = async (actor: string, peer: string) => {
    const res = await api(actor, 'post', 'friend-requests')
      .send({ receiverId: peer })
      .expect(201);
    expect(res.body.status).toBe('PENDING');
    return res.body.id as string;
  };
  const feedback = async (reason: string, peer: string) => {
    const rows: { viewer_id: string; expires_at: Date; days: number }[] =
      await db.query(
        `SELECT viewer_id, expires_at,
        round(extract(epoch FROM expires_at-created_at)/86400)::int AS days
       FROM suggestion_feedback WHERE reason=$3 AND
       ((viewer_id=$1 AND target_id=$2) OR (viewer_id=$2 AND target_id=$1))
       ORDER BY viewer_id`,
        [viewer, peer, reason],
      );
    return rows;
  };
  const shown = (profiles: { id: string }[], id: string) =>
    profiles.some((profile) => profile.id === id);
  const stages: {
    action: string;
    target: string;
    targetVisible: boolean;
    reverseVisible: boolean;
    eligible: number;
    top10: string[];
  }[] = [];
  const check = async (
    action: string,
    peer: string,
    targetVisible: boolean,
    reverseVisible = targetVisible,
  ) => {
    const profiles = await all(viewer);
    const reverse = await all(peer);
    expect(shown(profiles, peer), action).toBe(targetVisible);
    expect(shown(reverse, viewer), action).toBe(reverseVisible);
    expect(shown(profiles, roles.control), action).toBe(true);
    stages.push({
      action,
      target: alias.get(peer)!,
      targetVisible,
      reverseVisible,
      eligible: profiles.length,
      top10: profiles.slice(0, 10).map((profile) => profile.username),
    });
  };

  const ranking = runtime.algorithm === 'cn_v1' ? fixture.b0Ranking : fixture.b2Ranking;
  await settle();
  expect((await read()).state).toBe('preparing');
  await recalculate(viewer, ...Object.values(roles));
  const baseline = await all(viewer);
  expect(baseline.map(({ id }) => id)).toEqual(ranking);
  expect(baseline[0]).not.toHaveProperty('score');
  await check('baseline', roles.dismiss, true);

  // Check the actual mobile page size, including the last partial page.
  const mobileIds: string[] = [];
  let cursor: string | undefined;
  do {
    const page = await read(viewer, 20, cursor);
    expect(page.state).toBe('ready');
    expect(page.data.length).toBeGreaterThan(0);
    expect(page.data.length).toBeLessThanOrEqual(20);
    mobileIds.push(...page.data.map(({ id }) => id));
    expect(mobileIds.length).toBeLessThanOrEqual(ranking.length);
    cursor = page.nextCursor ?? undefined;
  } while (cursor);
  expect(mobileIds).toEqual(ranking);

  const warm = { 10: [] as number[], 20: [] as number[] };
  const timedRead = async (limit: 10 | 20) => {
    const start = performance.now();
    const page = await read(viewer, limit);
    const elapsed = performance.now() - start;
    expect(page.state).toBe('ready');
    expect(page.data.map(({ id }) => id)).toEqual(ranking.slice(0, limit));
    expect(page.data.every(p => p.mutual?.state === 'available')).toBe(true);
    return elapsed;
  };
  for (let i = 0; i < 55; i++) {
    if (i === 5) for (const samples of Object.values(phases)) samples.length = 0;
    if (i % 5 === 0) await runtime.tick();
    for (const limit of [10, 20] as const) {
      const elapsed = await timedRead(limit);
      if (i >= 5) warm[limit].push(elapsed);
    }
  }

  const sequentialStages = Object.fromEntries(Object.entries(phases).map(([key, values]) =>
    [key, distribution(values, values.length)]));
  // Short single-viewer bursts, separate from steady multi-user load testing.
  const bursts = [];
  if (process.env.DISCOVERY_TEST_SNAP_BURSTS === 'true') {
    for (const concurrency of [10, 25, 50]) {
      const samples: number[] = [];
      for (let i = 0; i < 100 / concurrency; i++) {
        await runtime.tick();
        samples.push(...await Promise.all(Array.from({ length: concurrency }, () => timedRead(20))));
      }
      bursts.push({ concurrency, ...distribution(samples, 100) });
    }
  }

  await beforeMutations?.();
  const dismissPath = `recommendations/${roles.dismiss}/dismiss`;
  await api(viewer, 'post', dismissPath).expect(204);
  const dismissed = await feedback('DISMISS', roles.dismiss);
  expect(dismissed).toMatchObject([{ viewer_id: viewer, days: 14 }]);
  await api(viewer, 'post', dismissPath).expect(204);
  expect(await feedback('DISMISS', roles.dismiss)).toEqual(dismissed);
  await recalculate(viewer, roles.dismiss);
  await check('dismiss', roles.dismiss, false, true);

  const outgoing = await send(viewer, roles.cancel);
  await check('pending', roles.cancel, false);
  const cancelled = await api(
    viewer,
    'post',
    `friend-requests/${outgoing}/cancel`,
  ).expect(200);
  expect(cancelled.body.status).toBe('CANCELLED');
  const outgoingList = await api(
    viewer,
    'get',
    'friend-requests?direction=outgoing',
  ).expect(200);
  expect(outgoingList.body.data).toHaveLength(0);
  expect(
    (await feedback('CANCEL', roles.cancel)).map((row) => row.days),
  ).toEqual([7, 7]);
  await recalculate(viewer, roles.cancel);
  await check('cancel', roles.cancel, false);

  const incoming = await send(roles.reject, viewer);
  const rejected = await api(
    viewer,
    'post',
    `friend-requests/${incoming}/reject`,
  ).expect(200);
  expect(rejected.body.status).toBe('REJECTED');
  expect(
    (await api(viewer, 'get', 'friend-requests').expect(200)).body.data,
  ).toHaveLength(0);
  expect(
    (await feedback('REJECT', roles.reject)).map((row) => row.days),
  ).toEqual([30, 30]);
  await recalculate(viewer, roles.reject);
  await check('reject', roles.reject, false);

  const pendingBlock = await send(roles.block, viewer);
  await api(viewer, 'put', `blocks/${roles.block}`).expect(204);
  await api(viewer, 'get', `profiles/${roles.block}`).expect(404);
  await api(roles.block, 'get', `profiles/${viewer}`).expect(404);
  expect(
    (await api(viewer, 'get', 'blocks').expect(200)).body.data,
  ).toMatchObject([{ id: roles.block }]);
  await recalculate(viewer, roles.block);
  await check('block', roles.block, false);
  await api(viewer, 'delete', `blocks/${roles.block}`).expect(204);
  const blockedRequest = await api(
    viewer,
    'get',
    `friend-requests/${pendingBlock}`,
  ).expect(200);
  expect(blockedRequest.body.status).toBe('CANCELLED');
  await recalculate(viewer, roles.block);
  await check('unblock', roles.block, true);

  const accepted = await send(viewer, roles.accept_unfriend);
  const resolved = await api(
    roles.accept_unfriend,
    'post',
    `friend-requests/${accepted}/accept`,
  ).expect(200);
  expect(resolved.body.status).toBe('ACCEPTED');
  const friends = await api(viewer, 'get', 'friends?limit=50').expect(200);
  expect(shown(friends.body.data, roles.accept_unfriend)).toBe(true);
  await recalculate(viewer, roles.accept_unfriend);
  await check('accept', roles.accept_unfriend, false);
  await api(viewer, 'delete', `friends/${roles.accept_unfriend}`).expect(204);
  expect(
    (await feedback('UNFRIEND', roles.accept_unfriend)).map((row) => row.days),
  ).toEqual([30, 30]);
  await recalculate(viewer, roles.accept_unfriend);
  await check('unfriend', roles.accept_unfriend, false);

  const privacy = (patch: {
    recommendable?: boolean;
    mutualVisibility?: boolean;
  }) => api(roles.privacy, 'patch', 'me/privacy').send(patch).expect(200);
  await privacy({ mutualVisibility: false });
  const mutual = await api(
    viewer,
    'get',
    `profiles/${roles.privacy}/mutual-friends`,
  ).expect(200);
  expect(mutual.body).toMatchObject({ state: 'hidden', count: null, data: [] });
  await recalculate(viewer, roles.privacy);
  await check('hide_mutual', roles.privacy, true);
  await privacy({ recommendable: false });
  await recalculate(viewer, roles.privacy);
  await check('privacy_opt_out', roles.privacy, false, true);
  await privacy({ recommendable: true, mutualVisibility: true });
  await recalculate(viewer, roles.privacy);
  await check('privacy_opt_in', roles.privacy, true);

  await db.query(
    "UPDATE suggestion_feedback SET expires_at=clock_timestamp()-interval '1 second'",
  );
  await recalculate(
    viewer,
    roles.dismiss,
    roles.cancel,
    roles.reject,
    roles.accept_unfriend,
  );
  for (const role of [
    'dismiss',
    'cancel',
    'reject',
    'accept_unfriend',
  ] as const)
    await check(`expired_${role}`, roles[role], true);
  expect((await all(viewer)).map(({ id }) => id)).toEqual(ranking);

  return {
    algorithm: runtime.algorithm,
    seed: fixture.seed,
    profiles: fixture.users.length,
    friendships: fixture.friendships.length,
    viewer: alias.get(viewer),
    mobilePageIdsChecked: mobileIds.length,
    sequentialStages,
    httpCachedTop20Bursts: bursts,
    httpCachedTop10: { warmups: 5, concurrency: 1, ...distribution(warm[10], 50) },
    httpCachedTop20: { warmups: 5, concurrency: 1, ...distribution(warm[20], 50) },
    feedbackDays: { dismiss: 14, cancel: 7, reject: 30, unfriend: 30 },
    stages,
  };
}
