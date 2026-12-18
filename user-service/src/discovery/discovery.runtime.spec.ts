import 'reflect-metadata';
import { ConfigService } from '@nestjs/config';
import type { Redis } from 'ioredis';
import type { DataSource } from 'typeorm';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { DiscoveryRuntime } from './discovery.runtime.js';
import { GraphClient } from './graph.client.js';

function claim(id: string) {
  return { user_id: id, priority: 2, request_version: '1', lease_token: id };
}

function worker() {
  const config = new ConfigService({ NODE_ENV: 'test' });
  const db = { query: vi.fn().mockResolvedValue([]) };
  const runtime = new DiscoveryRuntime(
    config,
    new GraphClient(config),
    db as unknown as DataSource,
    { status: 'ready' } as Redis,
  );
  const fresh = vi.spyOn(runtime, 'fresh', 'get').mockReturnValue(true);
  vi.spyOn(runtime, 'graphAvailable', 'get').mockReturnValue(true);
  vi.spyOn(runtime, 'cache').mockResolvedValue(null);
  const compute = vi.spyOn(runtime, 'compute').mockResolvedValue('published');
  const take = vi.spyOn(runtime, 'claimRefresh').mockResolvedValue([]);
  const finish = vi
    .spyOn(runtime, 'finishRefresh')
    .mockResolvedValue(undefined);
  return { runtime, take, compute, finish, fresh };
}

describe('recommendation refresh batches', () => {
  afterEach(() => vi.restoreAllMocks());

  it('finishes one batch before taking the next and stops on an empty queue', async () => {
    const { runtime, take, compute, finish } = worker();
    take
      .mockResolvedValueOnce(['a', 'b', 'c'].map(claim))
      .mockResolvedValueOnce([claim('d')]);
    compute.mockResolvedValueOnce('locked');
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(3);
    expect(finish).toHaveBeenCalledWith(claim('a'), false);
    expect(finish).toHaveBeenCalledWith(claim('d'), true);
    expect(finish.mock.invocationCallOrder[2]).toBeLessThan(
      take.mock.invocationCallOrder[1]!,
    );
  });

  it('bounds claims even if the queue never empties', async () => {
    const { runtime, take } = worker();
    vi.spyOn(performance, 'now').mockReturnValue(0);
    take.mockResolvedValue(['a', 'b', 'c'].map(claim));
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(20);
  });

  it('finishes a slow batch and leaves further work for the next tick', async () => {
    const { runtime, take, finish } = worker();
    const clock = vi.spyOn(performance, 'now').mockReturnValue(0);
    take.mockResolvedValueOnce([claim('a')]);
    finish.mockImplementationOnce(async () => {
      clock.mockReturnValue(1000);
    });
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(1);
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(2);
  });

  it('rechecks freshness between claims', async () => {
    const { runtime, take, finish, fresh } = worker();
    take.mockResolvedValueOnce([claim('a')]);
    finish.mockImplementationOnce(async () => {
      fresh.mockReturnValue(false);
    });
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(1);
  });

  it('keeps the worker busy until all acknowledgements settle after one fails', async () => {
    const { runtime, take, finish } = worker();
    let release!: () => void;
    const pending = new Promise<void>((resolve) => {
      release = resolve;
    });
    take.mockResolvedValueOnce([claim('a'), claim('b')]);
    finish
      .mockRejectedValueOnce(new Error('ack failed'))
      .mockReturnValueOnce(pending);
    const pass = expect(runtime.refresh()).rejects.toThrow('ack failed');
    await vi.waitFor(() => expect(finish).toHaveBeenCalledTimes(2));
    await runtime.refresh();
    const callsWhilePending = take.mock.calls.length;
    release();
    await pass;
    expect(callsWhilePending).toBe(1);
    await runtime.refresh();
    expect(take).toHaveBeenCalledTimes(2);
  });
});
