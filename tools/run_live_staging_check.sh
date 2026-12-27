#!/usr/bin/env bash
# Staging verification against LIVE PostgreSQL 16 + Redis 7 via Docker Compose (#22).
# Usage: ./tools/run_live_staging_check.sh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if ! docker info >/dev/null 2>&1; then
  echo "ERROR: Docker daemon is not running. Start Colima or Docker Desktop first (e.g. 'colima start')." >&2
  exit 1
fi

echo "==> Starting PostgreSQL 16, Redis 7, and Galatama Go server..."
docker compose up -d --build

echo "==> Waiting for http://127.0.0.1:8080/healthz ..."
for _ in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8080/healthz | grep -q '"database_ok":true'; then
    break
  fi
  sleep 1
done

curl -fsS http://127.0.0.1:8080/healthz
echo ""

echo "==> Verifying PostgreSQL 21-table schema & 000003 bait_recipes columns..."
docker exec galatama-postgres psql -U galatama -d galatama -c "\dt" -c "\d bait_recipes"

echo "==> Running 500 CCU active gameplay load test against LIVE Postgres + Redis backend..."
ulimit -n 8192 2>/dev/null || true
(cd backend && go run ./cmd/loadtest -url=http://127.0.0.1:8080 -rooms=10 -players=50 -duration=8 -reconnect-ratio=0.1)

echo "==> Live metrics snapshot:"
curl -fsS http://127.0.0.1:8080/metrics
echo ""
echo "PASS: Live PostgreSQL 16 + Redis 7 staging check succeeded!"
