import 'reflect-metadata';
import type { INestApplication } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { validateGatewayEnvironment } from '@loccoc/common';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import request from 'supertest';
import { ServiceProxyController } from '../src/service-proxy.controller.js';
import { configureGateway } from '../src/bootstrap.js';
import { SERVICE_ROUTES } from '../src/service-routes.js';

const gatewayInput = {
  NODE_ENV: 'test',
  REDIS_URL: 'redis://127.0.0.1:6379',
  CORS_ORIGINS: 'http://localhost:3000',
};

describe.each([
  { name: 'local defaults', overrides: {}, admin: 'http://127.0.0.1:8086', payment: 'http://127.0.0.1:8085' },
  {
    name: 'explicit gateway URLs',
    overrides: { ADMIN_SERVICE_URL: 'http://admin-service:9086', PAYMENT_SERVICE_URL: 'https://payment.example:9085' },
    admin: 'http://admin-service:9086', payment: 'https://payment.example:9085',
  },
])('business routing with $name', ({ overrides, admin, payment }) => {
  let app: INestApplication;
  let upstream: ReturnType<typeof vi.fn<typeof fetch>>;

  beforeEach(async () => {
    upstream = vi.fn<typeof fetch>().mockResolvedValue(new Response('{"ok":true}', {
      headers: { 'content-type': 'application/json' },
    }));
    vi.stubGlobal('fetch', upstream);
    const config = new ConfigService(validateGatewayEnvironment({ ...gatewayInput, ...overrides }));
    const module = await Test.createTestingModule({
      controllers: [ServiceProxyController],
      providers: [{ provide: ConfigService, useValue: config }],
    }).compile();
    app = module.createNestApplication();
    configureGateway(app);
    await app.init();
  });

  afterEach(async () => { vi.unstubAllGlobals(); await app?.close(); });

  it.each([
    ['/admin/tiers', 'admin'],
    ['/payments/orders', 'payment'],
    ['/subscriptions/me', 'payment'],
  ])('forwards %s with its configured URL and query', async (path, service) => {
    await request(app.getHttpServer()).get(`${path}?page=2`).expect(200, { ok: true });
    const [url, init] = upstream.mock.calls[0];
    expect(String(url)).toBe(`${service === 'admin' ? admin : payment}${path}?page=2`);
    expect(init?.method).toBe('GET');
  });

  it('forwards the admin-selected comment display level and bearer token', async () => {
    const path = '/admin/comment-reviews/post-id/comment-id';
    const decision = { version: 2, status: 'APPROVED', displayLevel: 'HATE' };
    upstream.mockResolvedValueOnce(new Response(null, { status: 204 }));
    await request(app.getHttpServer()).post(path).set('Authorization', 'Bearer reviewer').send(decision).expect(204);
    const [url, init] = upstream.mock.calls[0];
    expect(String(url)).toBe(admin + path);
    expect(new Headers(init?.headers).get('authorization')).toBe('Bearer reviewer');
    expect(JSON.parse(String(init?.body))).toEqual(decision);
  });

  it('returns 502 when Payment is unavailable', async () => {
    upstream.mockRejectedValueOnce(new Error('connection refused'));
    const response = await request(app.getHttpServer()).get('/payments/orders').expect(502);
    expect(response.body).toMatchObject({ statusCode: 502, message: 'Upstream service unavailable' });
  });

  it('forwards versioned comment moderation actions to Post', async () => {
    const path = '/posts/post-id/comments/comment-id/moderation?view=EXPANDED';
    const action = { contentVersion: 2, action: 'REQUEST_REVIEW' };
    await request(app.getHttpServer()).put(path).set('Authorization', 'Bearer author').send(action).expect(200);
    const [url, init] = upstream.mock.calls[0];
    expect(String(url)).toBe('http://127.0.0.1:8089' + path);
    expect(init?.method).toBe('PUT');
    expect(new Headers(init?.headers).get('authorization')).toBe('Bearer author');
    expect(JSON.parse(String(init?.body))).toEqual(action);
  });
});

describe('business upstream configuration validation', () => {
  it.each(['ADMIN_SERVICE_URL', 'PAYMENT_SERVICE_URL'])('rejects invalid %s before serving requests', (key) => {
    expect(() => validateGatewayEnvironment({ ...gatewayInput, [key]: 'not-a-url' })).toThrow(key);
    expect(() => validateGatewayEnvironment({ ...gatewayInput, [key]: 'ftp://upstream.example' })).toThrow(key);
  });
});

describe('AI gateway configuration after merging main', () => {
  it('retains the default AI upstream and numeric rate limits', () => {
    expect(validateGatewayEnvironment(gatewayInput)).toMatchObject({
      AI_SERVICE_URL: 'http://127.0.0.1:8087',
      AI_RATE_LIMIT_MAX: 5,
      AI_RATE_LIMIT_WINDOW_MS: 60000,
    });
  });

  it('routes Moments and posts together and enhancement to unified Python AI', () => {
    expect(validateGatewayEnvironment(gatewayInput)).toMatchObject({
      AI_SERVICE_URL: 'http://127.0.0.1:8087',
      POST_SERVICE_URL: 'http://127.0.0.1:8089',
    });
    expect(SERVICE_ROUTES.moments.urlConfigKey).toBe('POST_SERVICE_URL');
    expect(SERVICE_ROUTES.posts.urlConfigKey).toBe('POST_SERVICE_URL');
  });

  it('allows enhancement to stay unconfigured without blocking unrelated Gateway routes', () => {
    expect(validateGatewayEnvironment({ ...gatewayInput, AI_SERVICE_TOKEN: '' }).AI_SERVICE_TOKEN).toBe('');
    expect(() => validateGatewayEnvironment({ ...gatewayInput, AI_SERVICE_TOKEN: 'short' })).toThrow('AI_SERVICE_TOKEN');
  });

  it('validates and converts explicit AI settings', () => {
    expect(validateGatewayEnvironment({
      ...gatewayInput, AI_SERVICE_URL: 'https://ai.example',
      AI_RATE_LIMIT_MAX: '3', AI_RATE_LIMIT_WINDOW_MS: '120000',
    })).toMatchObject({ AI_RATE_LIMIT_MAX: 3, AI_RATE_LIMIT_WINDOW_MS: 120000 });
  });

  it.each([
    ['AI_SERVICE_URL', 'ftp://ai.example'],
    ['AI_RATE_LIMIT_MAX', '0'],
    ['AI_RATE_LIMIT_WINDOW_MS', '-1'],
  ])('rejects invalid %s', (key, value) => {
    expect(() => validateGatewayEnvironment({ ...gatewayInput, [key]: value })).toThrow(key);
  });
});
