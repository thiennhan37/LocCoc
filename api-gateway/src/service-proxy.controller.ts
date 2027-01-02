import { All, Controller, Req, Res, Put, Post, NotFoundException, ServiceUnavailableException, PayloadTooLargeException, BadRequestException } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { ConfigService } from '@nestjs/config';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import type { Response } from 'express';
import { Public, type AuthenticatedUser, type RequestWithId } from '@loccoc/common';
import { SERVICE_ROUTES, type ServiceName } from './service-routes.js';

const HOP_BY_HOP_HEADERS = new Set([
  'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization',
  'proxy-connection', 'te', 'trailer', 'transfer-encoding', 'upgrade',
]);

const REQUEST_ONLY_HEADERS = new Set(['host', 'content-length', 'expect']);

@Controller()
export class ServiceProxyController {
  constructor(private readonly config: ConfigService) {}

  @All(['posts', 'posts/*path'])
  @Public()
  forwardToPosts(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    return this.forwardJson('posts', request, response);
  }

  @All('auth/*path')
  forwardToAuth(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('auth', request, response);
  }

  @All(['notifications', 'notifications/*path'])
  forwardNotifications(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('notifications', request, response);
  }

  @Put('users/me/media/:kind')
  @Throttle({ default: { limit: 10, ttl: 60000 } })
  forwardMedia(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    return this.forwardJson('users', request, response);
  }

  @All('users/*path')
  forwardToUsers(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('users', request, response);
  }

  @All('admin/*path')
  forwardToAdmin(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('admin', request, response);
  }

  @All('payments/*path')
  forwardToPayments(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('payments', request, response);
  }

  @All('subscriptions/*path')
  forwardToSubscriptions(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson('subscriptions', request, response);
  }

  @Post("moments/search")
  @Throttle({ default: { limit: 30, ttl: 60000 } })
  forwardMomentSearch(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    return this.forwardJson("moments", request, response);
  }

  @Put("moments/:id/image")
  @Throttle({ default: { limit: 10, ttl: 60000 } })
  forwardMomentImage(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    return this.forwardJson("moments", request, response);
  }

  @All(["moments", "moments/*path"])
  forwardToMoments(
    @Req() request: RequestWithId,
    @Res() response: Response,
  ): Promise<void> {
    return this.forwardJson("moments", request, response);
  }

  @All('ai/*path')
  @Public()
  forwardToAi(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    // Internal search/index capabilities are never exposed under the image API.
    if (this.getPath(request).split('/')[0] === 'internal') throw new NotFoundException();
    return this.forwardRaw('ai', request, response);
  }

  @All('chat/*path')
  forwardToChat(@Req() request: RequestWithId, @Res() response: Response): Promise<void> {
    return this.forwardJson('chat', request, response);
  }

  private async forwardJson(service: ServiceName, request: RequestWithId, response: Response): Promise<void> {
    const target = this.buildTarget(service, request);
    const headers = this.buildRequestHeaders(service, request);

    const hasBody = !["GET", "HEAD"].includes(request.method);
    const mediaUpload =
      request.method === "PUT" &&
      (/^\/users\/me\/media\/(avatar|cover)$/.test(request.path) ||
       /^\/moments\/[0-9a-f-]{36}\/image$/.test(request.path));
    let body: string | Buffer | undefined =
      hasBody && request.body !== undefined
        ? JSON.stringify(request.body)
        : undefined;
    if (mediaUpload) {
      const mime = request.headers["content-type"];
      if (
        !["image/jpeg", "image/png", "image/webp"].includes(mime ?? "") ||
        request.headers["content-encoding"]
      )
        throw new BadRequestException("Use JPEG, PNG or WebP");
      const limit = (request.path.endsWith("/avatar") ? 5 : 10) * 1024 * 1024;
      if (Number(request.headers["content-length"]) > limit) {
        await this.drainRejectedBody(request);
        throw new PayloadTooLargeException();
      }
      const chunks: Buffer[] = [];
      let length = 0;
      const timer = setTimeout(() => request.destroy(), 30000);
      try {
        for await (const chunk of request.iterator({
          destroyOnReturn: false,
        })) {
          const bytes = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
          length += bytes.length;
          if (length > limit) {
            request.resume();
            throw new PayloadTooLargeException();
          }
          chunks.push(bytes);
        }
      } finally {
        clearTimeout(timer);
      }
      body = Buffer.concat(chunks);
    }
    if (body && !headers.has("content-type"))
      headers.set("content-type", "application/json");

    try {
      const upstream = await fetch(target, {
        method: request.method, headers,
        body: Buffer.isBuffer(body) ? new Uint8Array(body) : body,
        redirect: 'manual', signal: AbortSignal.timeout(
          request.method === 'POST' && request.path === '/posts/photos/enhance' ? 75000 : mediaUpload ? 60000 : 15000),
      });
      response.status(upstream.status);
      this.copyResponseHeaders(upstream.headers, response);
      response.send(Buffer.from(await upstream.arrayBuffer()));
    } catch (error) {
      this.handleUpstreamError(error, request, response);
    }
  }

  private async forwardRaw(service: ServiceName, request: RequestWithId, response: Response): Promise<void> {
    const target = this.buildTarget(service, request);
    const headers = this.buildRequestHeaders(service, request);
    if (service === 'ai' && this.getPath(request) === 'images/enhance') {
      const token = this.config.get<string>('AI_SERVICE_TOKEN');
      if (!token || token.length < 32) throw new ServiceUnavailableException('AI service authentication unavailable');
      headers.set('x-service-token', token);
    }
    const hasBody = !['GET', 'HEAD'].includes(request.method);
    const abortController = new AbortController();
    let clientDisconnected = false;
    let responseFinished = false;

    const abortUpstream = () => {
      clientDisconnected = true;
      abortController.abort();
    };
    const markFinished = () => { responseFinished = true; };
    const abortOnPrematureClose = () => {
      if (!responseFinished) abortUpstream();
    };

    request.once('aborted', abortUpstream);
    response.once('finish', markFinished);
    response.once('close', abortOnPrematureClose);

    try {
      const init: RequestInit & { duplex?: 'half' } = {
        method: request.method,
        headers,
        body: hasBody ? request as unknown as BodyInit : undefined,
        redirect: 'manual',
        signal: abortController.signal,
      };
      if (hasBody) init.duplex = 'half';

      const upstream = await fetch(target, init);
      response.status(upstream.status);
      this.copyResponseHeaders(upstream.headers, response);

      if (!upstream.body) {
        response.end();
        return;
      }
      await pipeline(Readable.fromWeb(upstream.body as never), response);
    } catch (error) {
      if (clientDisconnected || abortController.signal.aborted) {
        if (!response.destroyed && !response.writableEnded) response.destroy();
        return;
      }
      this.handleUpstreamError(error, request, response);
    } finally {
      request.removeListener('aborted', abortUpstream);
      response.removeListener('finish', markFinished);
      response.removeListener('close', abortOnPrematureClose);
    }
  }

  private buildTarget(service: ServiceName, request: RequestWithId): URL {
    const route = SERVICE_ROUTES[service];
    const baseUrl = this.config.getOrThrow<string>(route.urlConfigKey).replace(/\/$/, '');
    const path = this.getPath(request);
    const target = new URL(`${baseUrl}${route.prefix}${path ? `/${path}` : ''}`);
    target.search = new URL(request.originalUrl, 'http://gateway.internal').search;
    return target;
  }

  private buildRequestHeaders(service: ServiceName, request: RequestWithId): Headers {
    const headers = new Headers();
    const blocked = new Set([
      ...HOP_BY_HOP_HEADERS,
      ...REQUEST_ONLY_HEADERS,
      'x-service-token',
      'x-ai-actor', 'x-ai-metadata',
      'x-user-id',
      'x-user-role',
      'x-user-roles',
      'x-internal-gateway-secret',
      'x-forwarded-for',
      'x-real-ip',
      ...this.connectionHeaderNames(request.headers.connection),
    ]);
    for (const [name, value] of Object.entries(request.headers)) {
      if (blocked.has(name.toLowerCase()) || Array.isArray(value) || value === undefined) continue;
      headers.set(name, value);
    }
    headers.set('x-request-id', request.requestId);
    const internalSecretKey = service === 'admin'
      ? 'ADMIN_INTERNAL_GATEWAY_SECRET'
      : service === 'payments' || service === 'subscriptions'
        ? 'PAYMENT_INTERNAL_GATEWAY_SECRET'
        : undefined;
    const internalSecret = internalSecretKey ? this.config.get<string>(internalSecretKey) : undefined;
    if (internalSecret) headers.set('x-internal-gateway-secret', internalSecret);
    const user = (request as RequestWithId & { user?: AuthenticatedUser }).user;
    if (user) {
      headers.set('x-user-id', user.userId);
      headers.set('x-user-role', user.role);
    }
    const clientIp = request.ip ?? request.socket.remoteAddress ?? 'unknown';
    headers.set('x-forwarded-for', clientIp);
    headers.set('x-real-ip', clientIp);
    return headers;
  }

  private copyResponseHeaders(upstreamHeaders: Headers, response: Response): void {
    const blocked = new Set([...HOP_BY_HOP_HEADERS, ...this.connectionHeaderNames(upstreamHeaders.get('connection'))]);
    upstreamHeaders.forEach((value, name) => {
      if (!blocked.has(name.toLowerCase())) response.setHeader(name, value);
    });
  }

  private connectionHeaderNames(value: string | string[] | undefined | null): string[] {
    const header = Array.isArray(value) ? value.join(',') : value;
    return String(header ?? '').split(',').map((name) => name.trim().toLowerCase()).filter(Boolean);
  }

  private handleUpstreamError(error: unknown, request: RequestWithId, response: Response): void {
    if (response.headersSent) {
      response.destroy(error instanceof Error ? error : undefined);
      return;
    }
    response.setHeader('Cache-Control', 'no-store');
    response.status(502).json({
      statusCode: 502,
      error: 'Bad Gateway',
      message: 'Upstream service unavailable',
      requestId: request.requestId,
    });
  }

  private async drainRejectedBody(request: RequestWithId): Promise<void> {
    // Drain without buffering so clients receive a 413 instead of a socket reset.
    await new Promise<void>((resolve) => {
      const finish = () => {
        clearTimeout(timer);
        request.off("end", finish);
        request.off("error", finish);
        resolve();
      };
      const timer = setTimeout(finish, 2000);
      request.once("end", finish);
      request.once("error", finish);
      request.resume();
    });
  }

  private getPath(request: RequestWithId): string {
    // Named routes do not carry the catch-all parameter.
    if (request.path === '/moments/search') return 'search';
    if (request.method === 'PUT' && request.params?.id !== undefined) {
      return request.path.slice('/moments/'.length);
    }
    // Named media routes have :kind instead of the wildcard parameter.
    if (request.method === 'PUT' && request.params?.kind !== undefined) {
      return request.path.slice('/users/'.length);
    }
    const wildcard = request.params?.path;
    return Array.isArray(wildcard) ? wildcard.join('/') : String(wildcard ?? '').replace(/^\//, '');
  }
}
