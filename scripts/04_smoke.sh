#!/usr/bin/env bash
# Smoke test: row counts agree across DuckDB/Postgres and Parquet variants exist.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_cmd duckdb
require_cmd podman

[[ -f "$DUCKDB_FILE" ]] || die "Missing $DUCKDB_FILE. Run: make setup"
[[ -f "$PARQUET_DIR/.done" ]] || die "Missing Parquet variants. Run: make setup"

podman container exists "$PG_CONTAINER" 2>/dev/null || die "Postgres container '$PG_CONTAINER' not found. Run: make setup"
podman start "$PG_CONTAINER" >/dev/null 2>&1 || true
for _ in $(seq 1 30); do pg_exec && break; sleep 1; done
pg_exec || die "Postgres is not ready"

log "Row counts (DuckDB vs Postgres):"
tables=(region nation supplier customer part partsupp orders lineitem)
fail=0
for t in "${tables[@]}"; do
  d=$(duckdb -no-agent -readonly -noheader -list "$DUCKDB_FILE" -c "SELECT count(*) FROM $t;")
  p=$(podman exec "$PG_CONTAINER" psql -U "$PG_USER" -d "$PG_DB" -tAc "SELECT count(*) FROM $t;")
  status="ok"
  if [[ "$d" != "$p" || "$d" == "0" ]]; then status="MISMATCH"; fail=1; fi
  printf '    %-9s duckdb=%-10s postgres=%-10s %s\n' "$t" "$d" "$p" "$status"
done

log "Parquet variants:"
for f in lineitem.parquet lineitem_sorted_shipdate.parquet lineitem_sorted_flag_shipdate.parquet lineitem_hive; do
  [[ -e "$PARQUET_DIR/$f" ]] && printf '    ok   %s\n' "$f" || { printf '    MISSING %s\n' "$f"; fail=1; }
done

log "DuckDB views:"
views=$(duckdb -no-agent -readonly -noheader -list "$DUCKDB_FILE" -c \
  "SELECT string_agg(view_name, ',') FROM (SELECT view_name FROM duckdb_views() WHERE NOT internal AND view_name IN ('lineitem_parquet','lineitem_sorted','lineitem_flag_sorted','lineitem_hive','lineitem_parquet_meta','lineitem_sorted_meta','lineitem_flag_sorted_meta','lineitem_hive_files') ORDER BY view_name);")
if [[ -n "$views" ]]; then printf '    ok   %s\n' "$views"; else printf '    MISSING lab views (run: make parquet)\n'; fail=1; fi

(( fail == 0 )) || die "Smoke test failed"
log "Smoke test passed. Try: make psql   |   make duckdb"
