#!/usr/bin/env bash
# Generate TPC-H at scale factor $SF into data/duckdb/tpch_sf$SF.duckdb.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_cmd duckdb

mkdir -p "$DUCKDB_DIR" "$DATA_DIR/tmp"
if [[ -f "$DUCKDB_FILE" && "$FORCE" != "1" ]]; then
  log "DuckDB database already exists: $DUCKDB_FILE (FORCE=1 to rebuild)"
  exit 0
fi

tmp="${DUCKDB_FILE}.tmp"
rm -f "$tmp" "$tmp.wal"

log "Generating TPC-H SF=$SF in DuckDB (downloads the tpch extension on first run)..."
duckdb -no-agent "$tmp" <<SQL
INSTALL tpch;
LOAD tpch;
CALL dbgen(sf=${SF});
SELECT 'lineitem'   AS table_name, count(*) AS rows FROM lineitem
UNION ALL SELECT 'orders',     count(*) FROM orders
UNION ALL SELECT 'customer',   count(*) FROM customer
UNION ALL SELECT 'part',       count(*) FROM part
UNION ALL SELECT 'partsupp',   count(*) FROM partsupp
UNION ALL SELECT 'supplier',   count(*) FROM supplier
UNION ALL SELECT 'nation',     count(*) FROM nation
UNION ALL SELECT 'region',     count(*) FROM region
ORDER BY table_name;
CHECKPOINT;
SQL

mv "$tmp" "$DUCKDB_FILE"
rm -f "$tmp.wal"
log "Wrote $DUCKDB_FILE"
