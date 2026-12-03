#!/bin/sh
set -eu

PORT="${PORT:-8080}"
LIBRETV_PORT="${LIBRETV_PORT:-3000}"
IPTV_PORT="${IPTV_PORT:-1905}"

# Normalize optional IPTV password prefix (used as /<IPTV_PASS>/admin & protected endpoints)
IPTV_PASS_RAW="${mpass:-${IPTV_PASS:-}}"
IPTV_PASS="$(printf '%s' "$IPTV_PASS_RAW" | sed 's#^/*##; s#/*$##')"
if [ -n "$IPTV_PASS" ]; then
  PASS_PREFIX="/$IPTV_PASS"
  export mpass="$IPTV_PASS"
  export IPTV_PASS="$IPTV_PASS"
else
  PASS_PREFIX=""
  unset mpass 2>/dev/null || true
  export IPTV_PASS=""
fi

export mport="$IPTV_PORT"
export mdataDir="${mdataDir:-/iptv/data}"
mkdir -p "$mdataDir"

if [ -z "${mhost:-}" ] && [ -n "${PUBLIC_URL:-}" ]; then
  export mhost="$PUBLIC_URL"
fi

# Wire LibreTV <-> internal IPTV loopback defaults unless user overrides
export LIVE_ALLOW_PRIVATE="${LIVE_ALLOW_PRIVATE:-1}"
export IPTV_INTERNAL_URL="${IPTV_INTERNAL_URL:-http://127.0.0.1:${IPTV_PORT}}"
if [ -z "${DEFAULT_LIVE_SOURCES:-}" ]; then
  DEFAULT_LIVE_SOURCES='[{"name":"akiralereal IPTV 全量聚合","url":"http://127.0.0.1:'"${IPTV_PORT}${PASS_PREFIX}"'/interface.m3u","epg":"http://127.0.0.1:'"${IPTV_PORT}${PASS_PREFIX}"'/playback.xml"}]'
  export DEFAULT_LIVE_SOURCES
fi

if [ -z "${DEFAULT_SOURCES:-}" ] && [ -f /app/fusion/default-sources.json ]; then
  DEFAULT_SOURCES="$(tr -d '\n\r' < /app/fusion/default-sources.json)"
  export DEFAULT_SOURCES
fi

# Generate Nginx reverse-proxy routing table
mkdir -p /etc/nginx/http.d /run/nginx /var/lib/nginx/tmp

IPTV_PASS_LOCATION=""
if [ -n "$IPTV_PASS" ]; then
  # Only emit dedicated prefix block for safe path characters
  if printf '%s' "$IPTV_PASS" | grep -Eq '^[A-Za-z0-9._-]+$'; then
    IPTV_PASS_LOCATION="
    location = /${IPTV_PASS} {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location ^~ /${IPTV_PASS}/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }"
  else
    echo "[fusion] WARNING: IPTV_PASS contains unsupported characters for Nginx path prefix; skipping /<IPTV_PASS>/ route." >&2
  fi
fi

cat > /etc/nginx/http.d/default.conf <<EOF
server {
    listen ${PORT} default_server;
    server_name _;

    # ---- LibreTV explicit static/API routes (prevent regex collision) ----
    location ^~ /_next/ {
        proxy_pass http://127.0.0.1:${LIBRETV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location ^~ /api/ {
        proxy_pass http://127.0.0.1:${LIBRETV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
    }

    location ^~ /icons/ {
        proxy_pass http://127.0.0.1:${LIBRETV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
    }

    location = /favicon.ico { proxy_pass http://127.0.0.1:${LIBRETV_PORT}; }
    location = /manifest.webmanifest { proxy_pass http://127.0.0.1:${LIBRETV_PORT}; }
    location = /player-poster.png { proxy_pass http://127.0.0.1:${LIBRETV_PORT}; }
    location = /robots.txt { proxy_pass http://127.0.0.1:${LIBRETV_PORT}; }

    # ---- IPTV proxy, relay, assets, logos & subscriptions ----
    location ^~ /proxy/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }

    location ^~ /relay/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }

    location ^~ /logo-cache/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location ^~ /logo-pack/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location ^~ /player-assets/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
    }

    location ^~ /assets/ {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
    }

    location = /interface.m3u {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location = /interface.txt {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location = /m3u {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location = /txt {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    location = /playback.xml {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
    }

    # All IPTV extractor channel short-IDs (numeric 6-12 digits or <prefix>-<id>)
    location ~ "^/(?:[0-9]{6,12}|[a-z0-9]+-[^/]+)$" {
        proxy_pass http://127.0.0.1:${IPTV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }
${IPTV_PASS_LOCATION}

    # ---- LibreTV frontend & SSR ----
    location / {
        proxy_pass http://127.0.0.1:${LIBRETV_PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_set_header Host \$http_host;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$forwarded_proto;
        proxy_buffering off;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }
}
EOF

nginx -t

IPTV_PID=""
LIBRETV_PID=""
NGINX_PID=""

cleanup() {
  echo "[fusion] Shutting down services..." >&2
  for pid in "$NGINX_PID" "$LIBRETV_PID" "$IPTV_PID"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  wait 2>/dev/null || true
}
trap cleanup TERM INT

echo "[fusion] Starting akiralereal/iptv on 127.0.0.1:${IPTV_PORT}..."
(cd /iptv && ulimit -c 0 && exec node app.js) &
IPTV_PID=$!

echo "[fusion] Starting LibreTV on 127.0.0.1:${LIBRETV_PORT}..."
(cd /app/libretv && PORT="$LIBRETV_PORT" HOSTNAME=127.0.0.1 exec node server.js) &
LIBRETV_PID=$!

# Wait briefly for LibreTV to bind before opening external Nginx port
i=0
while [ "$i" -lt 30 ]; do
  if node -e "fetch('http://127.0.0.1:${LIBRETV_PORT}/api/status').then(()=>process.exit(0)).catch(()=>process.exit(1))" 2>/dev/null; then
    break
  fi
  if ! kill -0 "$LIBRETV_PID" 2>/dev/null; then
    echo "[fusion] LibreTV exited during startup" >&2
    cleanup
    exit 1
  fi
  i=$((i + 1))
  sleep 0.5
done

echo "[fusion] Starting Nginx gateway on 0.0.0.0:${PORT}..."
nginx -g 'daemon off;' &
NGINX_PID=$!

# Supervise all child processes: exit if any dies so Docker/Zenavo restarts cleanly
while true; do
  for pid in "$IPTV_PID" "$LIBRETV_PID" "$NGINX_PID"; do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "[fusion] Process $pid exited unexpectedly; terminating container." >&2
      cleanup
      exit 1
    fi
  done
  sleep 2
done
