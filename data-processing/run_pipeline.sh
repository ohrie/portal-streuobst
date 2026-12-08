#!/bin/bash
#
# Scheduled server run: runs the data pipeline and restarts the tileserver
# afterwards.
#
# tileserver-gl opens streuobstwiesen.mbtiles once at startup. When the
# pipeline swaps in a new file, the running server keeps reading the old,
# already deleted one until it is restarted. Without a restart the map keeps
# showing outdated tiles.
#
# Cron (root), e.g.:
#   30 2 * * 1 /srv/data-streuobst/run_pipeline.sh >> /srv/data-streuobst/logs/cron.log 2>&1
#
# WEB_DEPLOY_PATH (directory containing the web app's docker-compose.yml with
# the tileserver service) comes from the environment or from .env, which the
# pipeline deployment writes.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

SERVICE="streuobstwiesen-pipeline"
# Traefik router of the tileserver in the web app's docker-compose.yml
TILESERVER_ROUTER="wiesentileserver"

log() { echo "$(date '+%F %T') $*"; }

env_value() { grep -E "^$1=" .env 2>/dev/null | tail -n 1 | cut -d= -f2-; }

WEB_DEPLOY_PATH="${WEB_DEPLOY_PATH:-$(env_value WEB_DEPLOY_PATH)}"

log "=== Pipeline run started ==="

docker compose pull --quiet "$SERVICE" || log "WARN: pull failed, using local image"

if ! docker compose up --exit-code-from "$SERVICE" "$SERVICE"; then
    log "ERROR: pipeline failed; tileserver not restarted (keeps serving the previous tiles)"
    exit 1
fi
log "Pipeline finished successfully"

if [ -z "$WEB_DEPLOY_PATH" ] || [ ! -f "$WEB_DEPLOY_PATH/docker-compose.yml" ]; then
    log "ERROR: WEB_DEPLOY_PATH not set or contains no docker-compose.yml; tileserver not restarted"
    exit 1
fi

log "Restarting tileserver in $WEB_DEPLOY_PATH"
if ! docker compose --project-directory "$WEB_DEPLOY_PATH" restart tileserver; then
    log "ERROR: tileserver restart failed"
    exit 1
fi

# Check that the tileserver has the current file open, not a deleted one.
container="$(docker compose --project-directory "$WEB_DEPLOY_PATH" ps -q tileserver)"
status="unknown"
for _ in $(seq 1 30); do
    sleep 2
    fds="$(docker exec "$container" sh -c 'ls -l /proc/[0-9]*/fd 2>/dev/null' | grep '\.mbtiles' || true)"
    if echo "$fds" | grep -q '(deleted)'; then
        status="deleted"
    elif [ -n "$fds" ]; then
        status="ok"
        break
    fi
done

case "$status" in
    ok) log "Tileserver serves the new tiles" ;;
    deleted) log "ERROR: tileserver still reads a deleted MBTiles file"; exit 1 ;;
    *) log "WARN: could not verify which MBTiles file the tileserver has open" ;;
esac

# Several containers with the same Traefik router are load-balanced by
# Traefik, and every other one may serve outdated tiles.
rule="$(docker inspect -f "{{index .Config.Labels \"traefik.http.routers.$TILESERVER_ROUTER.rule\"}}" "$container")"
count="$(docker ps -q --filter "label=traefik.http.routers.$TILESERVER_ROUTER.rule=$rule" | wc -l)"
if [ "$count" -gt 1 ]; then
    log "WARN: $count running containers share the Traefik router '$TILESERVER_ROUTER' ($rule):"
    docker ps --filter "label=traefik.http.routers.$TILESERVER_ROUTER.rule=$rule" --format '  {{.Names}} ({{.Label "com.docker.compose.project.working_dir"}})'
fi

log "=== Pipeline run done ==="
