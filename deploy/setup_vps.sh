#!/usr/bin/env bash
# Galatama Indonesia Online — Automated Production VPS Provisioner (Ubuntu 24.04)
# Installs Docker, Caddy (Auto Let's Encrypt HTTPS + WSS), UFW firewall,
# PostgreSQL 16 + Redis 7 + Go backend, versioned SQL migrations, and daily pg_dump backups.
#
# Usage on VPS (as root):
#   DOMAIN=api.galatama.id REPO_URL=https://github.com/ahmadhamdani-L/galatama.git bash setup_vps.sh
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/ahmadhamdani-L/galatama.git}"
APP_DIR="${APP_DIR:-/opt/galatama}"
PUBLIC_IP="$(curl -4 -fsS https://ifconfig.me || hostname -I | awk '{print $1}')"
DOMAIN="${DOMAIN:-${PUBLIC_IP//./-}.sslip.io}"

echo "=== [1/7] Galatama VPS Setup (Ubuntu 24.04) ==="
echo "  Public IP : ${PUBLIC_IP}"
echo "  Domain    : ${DOMAIN}"
echo "  App Dir   : ${APP_DIR}"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg git ufw jq debian-keyring debian-archive-keyring apt-transport-https cron rclone

echo "=== [2/7] Configuring UFW Firewall (22, 80, 443 only) ==="

ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "=== [3/7] Installing Docker Engine & Compose v2 ==="
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -qq
  apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker

echo "=== [4/7] Installing Caddy (Auto HTTPS TLS 1.3 + WebSocket WSS) ==="
if ! command -v caddy >/dev/null 2>&1; then
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq
  apt-get install -y -qq caddy
fi

echo "=== [5/7] Cloning / Updating Galatama Repository ==="
if [ ! -d "${APP_DIR}/.git" ]; then
  git clone --depth 1 "${REPO_URL}" "${APP_DIR}"
else
  git -C "${APP_DIR}" fetch origin main
  git -C "${APP_DIR}" merge --ff-only FETCH_HEAD
fi

cd "${APP_DIR}"

# Generate production .env once (idempotent — preserves existing secrets on re-deploy)
if [ ! -f "${APP_DIR}/.env" ]; then
  PG_PASS="$(openssl rand -hex 24)"
  JWT_SEC="$(openssl rand -hex 32)"
  ADM_KEY="$(openssl rand -hex 24)"
  original_umask="$(umask)"
  umask 077
  cat > "${APP_DIR}/.env" <<EOF
APP_ENV=production
TRUST_PROXY=true
GALATAMA_BIND_ADDR=127.0.0.1
GALATAMA_HTTP_PORT=8080
POSTGRES_USER=galatama
POSTGRES_PASSWORD=${PG_PASS}
POSTGRES_DB=galatama
DATABASE_URL=postgres://galatama:${PG_PASS}@postgres:5432/galatama?sslmode=disable
REDIS_URL=redis://redis:6379/0
JWT_SECRET=${JWT_SEC}
ADMIN_API_KEY=${ADM_KEY}
ALLOWED_ORIGINS=https://${DOMAIN}
GOOGLE_OAUTH_CLIENT_ID=
GOOGLE_PLAY_PACKAGE_NAME=id.galatama.online
GOOGLE_PLAY_SERVICE_ACCOUNT_JSON=
ADMOB_APP_ID=ca-app-pub-6953774620667597~4513378778
ADMOB_REWARDED_UNIT_ID=ca-app-pub-6953774620667597/8029475623,ca-app-pub-6953774620667597/1063083340,ca-app-pub-6953774620667597/8404039826,ca-app-pub-6953774620667597/2522614023,ca-app-pub-6953774620667597/6270287343
ADMOB_INTERSTITIAL_UNIT_ID=ca-app-pub-6953774620667597/2376165015
ENABLE_ADS=false
ENABLE_BILLING=false
ADMOB_SSV_SECRET=
EOF
  chmod 600 "${APP_DIR}/.env"
  umask "$original_umask"
  echo "  Generated strong production .env (chmod 600)"
fi

echo "=== [6/7] Building & Starting PostgreSQL 16 + Redis 7 + Galatama Go Server ==="
install -d -m 700 /etc/galatama
if [[ ! -f /etc/galatama/ops.env ]]; then
  install -m 600 deploy/ops.env.example /etc/galatama/ops.env
fi
install -m 700 deploy/ops.sh /usr/local/sbin/galatama-ops
if [[ "$(docker inspect -f '{{.State.Running}}' galatama-postgres 2>/dev/null || true)" == true ]]; then
  /usr/local/sbin/galatama-ops backup
fi
export TRUST_PROXY=true
docker compose up -d --build --wait --wait-timeout 180
curl -fsS --max-time 8 http://127.0.0.1:8080/healthz | jq -e '.status == "ok" and .database_ok and .redis_ok and .storage_mode == "postgres" and .coordinator_mode == "redis"'

echo "=== [7/7] Configuring Caddy HTTPS Reverse Proxy & Daily PostgreSQL Backups ==="
cat > /etc/caddy/Caddyfile <<EOF
${DOMAIN} {
    encode zstd gzip

    header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-Content-Type-Options "nosniff"
        X-Frame-Options "DENY"
        Referrer-Policy "no-referrer"
    }

    @blocked path /metrics
    respond @blocked 403

    reverse_proxy 127.0.0.1:8080 {
        header_up X-Real-IP {remote_host}
        flush_interval -1
    }
}
EOF
systemctl enable --now caddy
systemctl reload caddy

/usr/local/sbin/galatama-ops backup
/usr/local/sbin/galatama-ops restore-test
cat > /etc/cron.d/galatama-pg-backup <<'EOF'
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
0 20 * * * root /usr/local/sbin/galatama-ops backup
0 21 * * 0 root /usr/local/sbin/galatama-ops restore-test
*/5 * * * * root /usr/local/sbin/galatama-ops check
EOF
chmod 644 /etc/cron.d/galatama-pg-backup
systemctl enable --now cron
curl --retry 10 --retry-all-errors --retry-delay 5 -fsS --max-time 10 "https://${DOMAIN}/healthz" | jq -e '.status == "ok" and .database_ok and .redis_ok'
curl -fsS --max-time 10 "https://${DOMAIN}/privacy" >/dev/null
echo "=== DEPLOYMENT COMPLETE ==="
echo "  HTTPS API : https://${DOMAIN}/healthz"
echo "  WSS Game  : wss://${DOMAIN}/ws"
echo "  AdMob SSV : https://${DOMAIN}/api/v1/ads/admob/ssv"
echo "  Privacy   : https://${DOMAIN}/privacy"
echo "  Deletion  : https://${DOMAIN}/delete-account"
echo "  Configure encrypted backup destination and alert webhook in /etc/galatama/ops.env."
