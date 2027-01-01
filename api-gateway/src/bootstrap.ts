import { INestApplication, ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiExceptionFilter, RedactingLogger, requestIdMiddleware } from '@loccoc/common';
import helmet from 'helmet';
import type { NestExpressApplication } from '@nestjs/platform-express';

export function configureGateway(app: INestApplication): void {
  const config = app.get(ConfigService);
  const origins = config.getOrThrow<string>('CORS_ORIGINS').split(',').map((origin) => origin.trim());
  app.useLogger(new RedactingLogger());
  app.use(requestIdMiddleware);
  app.use(helmet({ contentSecurityPolicy: false, crossOriginEmbedderPolicy: false }));
  // Short <=7s video posts use JSON/base64 up to 22MB; all other JSON routes stay capped at 8MB.
  app.use((req: { path?: string; url?: string; headers: Record<string, string | string[] | undefined> }, res: { status: (code: number) => { json: (body: unknown) => void } }, next: () => void) => {
    const routePath = req.path ?? req.url?.split('?')[0];
    const contentType = String(req.headers['content-type'] ?? '');
    if (routePath !== '/posts/videos' && contentType.includes('application/json') && Number(req.headers['content-length'] ?? 0) > 8 * 1024 * 1024) {
      res.status(413).json({ statusCode: 413, message: 'Payload Too Large' });
      return;
    }
    next();
  });
  (app as NestExpressApplication).useBodyParser('json', { limit: '22mb' });
  app.enableCors({ origin: origins, credentials: true });
  // whitelist: true: Tự động lọc bỏ các field không được khai báo trong DTO.
  // forbidNonWhitelisted: true: Báo lỗi 400 nếu có field không được khai báo trong DTO.
  // transform: true: Tự động transform dữ liệu đầu vào sang DTO.
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  app.useGlobalFilters(new ApiExceptionFilter());
}
