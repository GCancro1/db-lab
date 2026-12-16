#!/usr/bin/env bash
# Remove all generated data and the lab Postgres container + volume.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if command -v podman >/dev/null 2>&1; then
  if podman container exists "$PG_CONTAINER" 2>/dev/null; then
    log "Removing container $PG_CONTAINER"
    podman rm -f "$PG_CONTAINER" >/dev/null 2>&1 || true
  fi
  if podman volume exists "$PG_VOLUME" 2>/dev/null; then
    log "Removing volume $PG_VOLUME"
    podman volume rm -f "$PG_VOLUME" >/dev/null 2>&1 || true
  fi
fi

if [[ -d "$DATA_DIR" ]]; then
  log "Removing $DATA_DIR"
  rm -rf "${DATA_DIR:?}"
fi

log "Clean. Rebuild with: make setup"
