# All-in-One LibreTV (Apple TV+ Frosted UI) + akiralereal/iptv Fusion Image
ARG IPTV_TAG=5.5.0

# ---- Stage 1: Build LibreTV Next.js Standalone ----
FROM node:22-alpine AS libretv-builder
WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm ci --no-audit --no-fund

COPY . .
ENV DOCKER_BUILD=1
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build

# ---- Stage 2: Combine with official akiralereal/iptv runtime ----
FROM akiralereal/iptv:${IPTV_TAG} AS runner

RUN apk add --no-cache nginx \
    && mkdir -p /app/libretv /app/fusion /run/nginx /var/lib/nginx/tmp

ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1
ENV PORT=8080
ENV mdataDir=/iptv/data

COPY --from=libretv-builder /app/.next/standalone /app/libretv/
COPY --from=libretv-builder /app/.next/static /app/libretv/.next/static
COPY --from=libretv-builder /app/public /app/libretv/public

COPY fusion/default-sources.json /app/fusion/default-sources.json
COPY fusion/nginx.conf /etc/nginx/nginx.conf
COPY fusion/entrypoint.sh /app/fusion/entrypoint.sh
RUN chmod +x /app/fusion/entrypoint.sh

EXPOSE 8080
VOLUME ["/iptv/data"]

ENTRYPOINT ["/sbin/tini", "--", "/app/fusion/entrypoint.sh"]
