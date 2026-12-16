#!/usr/bin/env bash
# Build the Parquet variants used by the column-store modules (M5, M6, M8, M9).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_cmd duckdb

[[ -f "$DUCKDB_FILE" ]] || die "Missing $DUCKDB_FILE. Run: make setup"

ROW_GROUP_SIZE=122880   # DuckDB default (~122k rows) made explicit

if [[ -f "$PARQUET_DIR/.done" && "$FORCE" != "1" ]]; then
  log "Parquet variants already exist: $PARQUET_DIR (FORCE=1 to rebuild)"
else
  mkdir -p "$PARQUET_DIR"
  rm -rf "${PARQUET_DIR:?}"/*
  log "Writing Parquet variants to $PARQUET_DIR ..."

  duckdb -no-agent "$DUCKDB_FILE" <<SQL
-- 1. Unsorted single file: baseline columnar scan.
COPY (SELECT * FROM lineitem)
  TO '${PARQUET_DIR}/lineitem.parquet' (FORMAT parquet, ROW_GROUP_SIZE ${ROW_GROUP_SIZE});

-- 2. Sorted by ship date: row-group min/max (zone maps) can skip blocks for date filters.
COPY (SELECT * FROM lineitem ORDER BY l_shipdate, l_orderkey)
  TO '${PARQUET_DIR}/lineitem_sorted_shipdate.parquet' (FORMAT parquet, ROW_GROUP_SIZE ${ROW_GROUP_SIZE});

-- 3. Sorted by (l_returnflag, l_shipdate): cluster-order prefix matters for pruning.
COPY (SELECT * FROM lineitem ORDER BY l_returnflag, l_shipdate, l_orderkey)
  TO '${PARQUET_DIR}/lineitem_sorted_flag_shipdate.parquet' (FORMAT parquet, ROW_GROUP_SIZE ${ROW_GROUP_SIZE});
SQL

  # 4. Hive-partitioned by ship year/month (one directory level per key).
  mkdir -p "$PARQUET_DIR/lineitem_hive"
  duckdb -no-agent "$DUCKDB_FILE" <<SQL
COPY (
  SELECT
    l_orderkey, l_partkey, l_suppkey, l_linenumber,
    l_quantity, l_extendedprice, l_discount, l_tax,
    l_returnflag, l_linestatus,
    l_shipdate, l_commitdate, l_receiptdate,
    l_shipinstruct, l_shipmode, l_comment,
    year(l_shipdate)  AS ship_year,
    month(l_shipdate) AS ship_month
  FROM lineitem
)
TO '${PARQUET_DIR}/lineitem_hive'
(FORMAT parquet, PARTITION_BY (ship_year, ship_month));
SQL
  date +%s > "$PARQUET_DIR/.done"
fi

# Views are cheap and idempotent; always (re)create them so experiment SQL can say
# `FROM lineitem_sorted` instead of spelling out absolute Parquet paths.
duckdb -no-agent "$DUCKDB_FILE" <<SQL
CREATE OR REPLACE VIEW lineitem_parquet AS
  SELECT * FROM read_parquet('${PARQUET_DIR}/lineitem.parquet');
CREATE OR REPLACE VIEW lineitem_sorted AS
  SELECT * FROM read_parquet('${PARQUET_DIR}/lineitem_sorted_shipdate.parquet');
CREATE OR REPLACE VIEW lineitem_flag_sorted AS
  SELECT * FROM read_parquet('${PARQUET_DIR}/lineitem_sorted_flag_shipdate.parquet');
CREATE OR REPLACE VIEW lineitem_hive AS
  SELECT * FROM read_parquet('${PARQUET_DIR}/lineitem_hive/*/*/*.parquet', hive_partitioning=true);
-- Metadata helpers (keep absolute paths inside the generation script so
-- experiment SQL stays SF-independent).
CREATE OR REPLACE VIEW lineitem_parquet_meta AS
  SELECT * FROM parquet_metadata('${PARQUET_DIR}/lineitem.parquet');
CREATE OR REPLACE VIEW lineitem_sorted_meta AS
  SELECT * FROM parquet_metadata('${PARQUET_DIR}/lineitem_sorted_shipdate.parquet');
CREATE OR REPLACE VIEW lineitem_flag_sorted_meta AS
  SELECT * FROM parquet_metadata('${PARQUET_DIR}/lineitem_sorted_flag_shipdate.parquet');
CREATE OR REPLACE VIEW lineitem_hive_files AS
  SELECT * FROM glob('${PARQUET_DIR}/lineitem_hive/*/*/*.parquet');
SQL

log "Parquet variants ready:"
ls -lh "$PARQUET_DIR" | sed 's/^/    /'
