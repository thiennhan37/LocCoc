# Dùng chung cho auth-service, user-service, chat-service và notification-service.
# Chọn service bằng build arg SERVICE, build từ thư mục gốc của repo:
#   docker build -f deploy/node-service.Dockerfile --build-arg SERVICE=user-service .
FROM node:24-bookworm-slim AS build
ARG SERVICE
WORKDIR /repo
RUN npm install --global pnpm@12.4.1
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY libs/common libs/common
COPY ${SERVICE} ${SERVICE}
RUN pnpm install --frozen-lockfile --filter "${SERVICE}..." \
  && pnpm --filter @loccoc/common build \
  && pnpm --filter "${SERVICE}" build \
  && pnpm --filter "${SERVICE}" deploy --prod --legacy /out \
  && cp -r "${SERVICE}/dist" /out/

FROM node:24-bookworm-slim
ENV NODE_ENV=production
WORKDIR /app
COPY --from=build /out ./
# User "node" có sẵn trong image, không chạy bằng quyền root.
USER node
CMD ["node", "dist/main.js"]
