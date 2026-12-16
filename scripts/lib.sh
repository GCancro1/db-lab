#!/usr/bin/env bash
# Shared helpers for lab scripts. Source this file.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Load config.env defaults, but let already-exported env vars win
# (so `SF=3 make setup` or `SF=3 ./scripts/01_gen_duckdb.sh` both work).
declare -A _lab_override=()
for _v in SF PG_PORT PG_CONTAINER PG_VOLUME PG_IMAGE PG_USER PG_PASSWORD PG_DB FORCE; do
  if [[ -n "${!_v+x}" ]]; then _lab_override[$_v]="${!_v}"; fi
done
set -a
# shellcheck disable=SC1091
source "$ROOT/config.env"
set +a
for _v in "${!_lab_override[@]}"; do
  printf -v "$_v" '%s' "${_lab_override[$_v]}"
done
unset _lab_override _v

FORCE="${FORCE:-0}"

DATA_DIR="$ROOT/data"
DUCKDB_DIR="$DATA_DIR/duckdb"
DUCKDB_FILE="$DUCKDB_DIR/tpch_sf${SF}.duckdb"
PARQUET_DIR="$DATA_DIR/parquet/sf${SF}"
CSV_DIR="$DATA_DIR/csv/sf${SF}"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "'$1' not found. Run: make prereqs"
}

pg_exec() {
  # Run a command inside the lab Postgres container as the lab user.
  podman exec "$PG_CONTAINER" pg_isready -U "$PG_USER" -d "$PG_DB" -q >/dev/null 2>&1
}
