FROM ghcr.io/pnpm/pnpm:12.25.1-alpine AS pnpm

FROM node:26-alpine AS base

ENV PNPM_HOME="/pnpm"
ENV PATH="$PNPM_HOME/bin:$PATH"

COPY --from=pnpm /opt/pnpm /opt/pnpm
RUN ln -s /opt/pnpm/pnpm /usr/local/bin/pnpm

# hadolint ignore=DL3018
RUN apk update && \
  apk upgrade

WORKDIR /app

COPY pnpm-lock.yaml package.json pnpm-workspace.yaml ./

FROM base AS prod-deps

RUN --mount=type=cache,id=pnpm,target=/pnpm/store pnpm fetch --prod && \
  pnpm install --prod --frozen-lockfile --offline

FROM base AS builder

RUN --mount=type=cache,id=pnpm,target=/pnpm/store pnpm fetch && \
  pnpm install --frozen-lockfile --offline

COPY tsconfig.json tsconfig.build.json ./
COPY src src

# Compile TypeScript into dist/ (also catches type errors at build time)
RUN pnpm run build

FROM zenika/alpine-chrome:with-puppeteer-xvfb AS runner

# hadolint ignore=DL3002
USER root

# hadolint ignore=DL3018
RUN apk upgrade --no-cache --available && \
  apk update && \
  apk add --no-cache \
  x11vnc \
  && \
  apk add --update --no-cache tzdata && \
  cp /usr/share/zoneinfo/Asia/Tokyo /etc/localtime && \
  echo "Asia/Tokyo" > /etc/timezone && \
  apk del tzdata

WORKDIR /app

# puppeteer-core is an ESM-only package and the Node.js bundled with the runner image
# does not support loading it via require(), so use the Node.js binary from the builder stage
COPY --from=builder /usr/local/bin/node /usr/local/bin/node

COPY package.json ./
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=builder /app/dist ./dist

COPY entrypoint.sh .
RUN chmod +x entrypoint.sh && mkdir -p /data /app/logs && chown chrome:chrome /data /app/logs

ENV TZ=Asia/Tokyo
ENV DISPLAY=:99
ENV NODE_ENV=production
ENV CHROMIUM_PATH=/usr/bin/chromium-browser
ENV NOTIFIED_PATH=/data/notified.json

USER chrome

ENTRYPOINT ["tini", "--"]
CMD ["/app/entrypoint.sh"]
