#!/usr/bin/env bash
# Database backup, isolated restore rehearsal and readiness checks.
set -euo pipefail
umask 077
config="${OPS_CONFIG:-/etc/galatama/ops.env}"
if [[ -f "$config" ]]; then source "$config"; fi
dir="${BACKUP_DIR:-/var/backups/galatama}"
pg="${POSTGRES_CONTAINER:-galatama-postgres}"
mode="${1:-check}"
notify_failure() {
    local message="Galatama $mode failed on $(hostname)"
    logger -t galatama -p user.err "$message" || true
    if [[ -n "${ALERT_WEBHOOK_URL:-}" ]]; then
        curl -fsS --max-time 8 -H 'Content-Type: application/json' --data "$(jq -nc --arg text "$message" '{text:$text}')" "$ALERT_WEBHOOK_URL" >/dev/null || true
    fi
}
trap 'rc=$?; if ((rc)); then notify_failure; fi' EXIT
case "$mode" in
    backup)
        mkdir -p "$dir"
        path="$dir/galatama_$(date -u +%Y%m%d_%H%M%S).dump"
        docker exec "$pg" sh -ec 'exec pg_dump -Fc --no-owner -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$path.partial"
        docker exec -i "$pg" pg_restore --list < "$path.partial" >/dev/null
        mv "$path.partial" "$path"
        if [[ -n "${BACKUP_REMOTE:-}" ]]; then
            rclone copyto "$path" "${BACKUP_REMOTE%/}/${path##*/}" --checksum
            rclone check "$dir" "$BACKUP_REMOTE" --include "/${path##*/}" --one-way --download
        fi
        find "$dir" -type f \( -name 'galatama_*.dump' -o -name 'galatama_*.sql.gz' -o -name 'galatama_*.dump.partial' \) -mmin +20160 -delete
        echo "$path"
        ;;
    restore-test)
        archive="${2:-$(find "$dir" -name 'galatama_*.dump' | sort | tail -1)}"
        test -s "$archive"
        # No network, no published ports and no live volumes.
        db=$(docker run --rm -d --network none -e POSTGRES_HOST_AUTH_METHOD=trust postgres:16-alpine)
        trap 'rc=$?; docker stop -t 3 "$db" >/dev/null; if ((rc)); then notify_failure; fi' EXIT
        for _ in {1..40}; do
            if docker exec "$db" pg_isready -h 127.0.0.1 -U postgres >/dev/null; then break; fi
            sleep 1
        done
        docker exec -i "$db" pg_restore --exit-on-error --no-owner --no-privileges -U postgres -d postgres < "$archive"
        docker exec "$db" psql -U postgres -v ON_ERROR_STOP=1 -c 'SELECT count(*) AS profiles FROM player_profiles' -c 'SELECT count(*) AS purchases FROM purchases'
        ;;
    check)
        endpoint="${HEALTH_URL:-http://127.0.0.1:8080/healthz}"
        curl -fsS --max-time 8 "$endpoint" | jq -e '.status=="ok" and .database_ok and .redis_ok and .storage_mode=="postgres" and .coordinator_mode=="redis"' >/dev/null
        test -n "$(find "$dir" -name 'galatama_*.dump' -mmin -1560 -size +0c -print -quit)"
        ;;
    *) echo "Usage: ops.sh backup | restore-test [archive] | check" >&2; exit 2 ;;
esac
