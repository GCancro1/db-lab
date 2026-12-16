#!/usr/bin/env bash
# Start the rootless-Podman Postgres container and load TPC-H into it (via CSV from DuckDB).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_cmd podman
require_cmd duckdb

[[ -f "$DUCKDB_FILE" ]] || die "Missing $DUCKDB_FILE. Run: make setup"

# --- 1. Ensure the container exists and is running -------------------------
if ! podman container exists "$PG_CONTAINER" 2>/dev/null; then
  log "Creating container $PG_CONTAINER from $PG_IMAGE"
  mkdir -p "$DATA_DIR/csv"
  podman run -d \
    --name "$PG_CONTAINER" \
    -e POSTGRES_USER="$PG_USER" \
    -e POSTGRES_PASSWORD="$PG_PASSWORD" \
    -e POSTGRES_DB="$PG_DB" \
    -p "127.0.0.1:${PG_PORT}:5432" \
    -v "${PG_VOLUME}:/var/lib/postgresql" \
    -v "${DATA_DIR}/csv:/csv:ro" \
    --shm-size 256m \
    "$PG_IMAGE" >/dev/null
elif ! podman ps --format '{{.Names}}' | grep -qx "$PG_CONTAINER"; then
  log "Starting existing container $PG_CONTAINER"
  podman start "$PG_CONTAINER" >/dev/null
fi

log "Waiting for Postgres to accept connections..."
ready=0
for _ in $(seq 1 60); do
  if pg_exec; then ready=1; break; fi
  sleep 1
done
(( ready == 1 )) || { podman logs --tail 30 "$PG_CONTAINER" >&2 || true; die "Postgres did not become ready"; }

psql_run() {
  podman exec -i "$PG_CONTAINER" psql -v ON_ERROR_STOP=1 -U "$PG_USER" -d "$PG_DB" "$@"
}

# --- 2. Skip if already loaded at this SF ----------------------------------
current_sf="$(psql_run -tAc "SELECT value FROM lab_meta WHERE key='sf'" 2>/dev/null || true)"
if [[ "$current_sf" == "$SF" && "$FORCE" != "1" ]]; then
  log "Postgres already loaded at SF=$SF (FORCE=1 or make reset to reload)"
  exit 0
fi

# --- 3. Export CSVs from DuckDB --------------------------------------------
if [[ ! -f "$CSV_DIR/lineitem.csv" || "$FORCE" == "1" ]]; then
  log "Exporting TPC-H CSVs to $CSV_DIR ..."
  mkdir -p "$CSV_DIR"
  rm -f "${CSV_DIR:?}"/*.csv
  for t in region nation supplier customer part partsupp orders lineitem; do
    duckdb -no-agent "$DUCKDB_FILE" -c "COPY (SELECT * FROM $t) TO '${CSV_DIR}/${t}.csv' (FORMAT csv, HEADER true);" >/dev/null
  done
fi

# --- 4. Create schema, COPY, then add constraints --------------------------
log "Loading tables into Postgres (COPY)..."
psql_run <<SQL
DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public;
SET search_path TO public;

CREATE TABLE region (
  r_regionkey integer,
  r_name      char(25),
  r_comment   varchar(152)
);
CREATE TABLE nation (
  n_nationkey integer,
  n_name      char(25),
  n_regionkey integer,
  n_comment   varchar(152)
);
CREATE TABLE part (
  p_partkey     integer,
  p_name        varchar(55),
  p_mfgr        char(25),
  p_brand       char(10),
  p_type        varchar(25),
  p_size        integer,
  p_container   char(10),
  p_retailprice numeric(12,2),
  p_comment     varchar(23)
);
CREATE TABLE supplier (
  s_suppkey   integer,
  s_name      char(25),
  s_address   varchar(40),
  s_nationkey integer,
  s_phone     char(15),
  s_acctbal   numeric(12,2),
  s_comment   varchar(101)
);
CREATE TABLE partsupp (
  ps_partkey    integer,
  ps_suppkey    integer,
  ps_availqty   integer,
  ps_supplycost numeric(12,2),
  ps_comment    varchar(199)
);
CREATE TABLE customer (
  c_custkey    integer,
  c_name       varchar(25),
  c_address    varchar(40),
  c_nationkey  integer,
  c_phone      char(15),
  c_acctbal    numeric(12,2),
  c_mktsegment char(10),
  c_comment    varchar(117)
);
CREATE TABLE orders (
  o_orderkey     bigint,
  o_custkey      integer,
  o_orderstatus  char(1),
  o_totalprice   numeric(12,2),
  o_orderdate    date,
  o_orderpriority char(15),
  o_clerk        char(15),
  o_shippriority integer,
  o_comment      varchar(79)
);
CREATE TABLE lineitem (
  l_orderkey    bigint,
  l_partkey     integer,
  l_suppkey     integer,
  l_linenumber  integer,
  l_quantity    numeric(12,2),
  l_extendedprice numeric(12,2),
  l_discount    numeric(12,2),
  l_tax         numeric(12,2),
  l_returnflag  char(1),
  l_linestatus  char(1),
  l_shipdate    date,
  l_commitdate  date,
  l_receiptdate date,
  l_shipinstruct char(25),
  l_shipmode    char(10),
  l_comment     varchar(44)
);

COPY region   FROM '/csv/sf${SF}/region.csv'   WITH (FORMAT csv, HEADER true);
COPY nation   FROM '/csv/sf${SF}/nation.csv'   WITH (FORMAT csv, HEADER true);
COPY supplier FROM '/csv/sf${SF}/supplier.csv' WITH (FORMAT csv, HEADER true);
COPY customer FROM '/csv/sf${SF}/customer.csv' WITH (FORMAT csv, HEADER true);
COPY part     FROM '/csv/sf${SF}/part.csv'     WITH (FORMAT csv, HEADER true);
COPY partsupp FROM '/csv/sf${SF}/partsupp.csv' WITH (FORMAT csv, HEADER true);
COPY orders   FROM '/csv/sf${SF}/orders.csv'   WITH (FORMAT csv, HEADER true);
COPY lineitem FROM '/csv/sf${SF}/lineitem.csv' WITH (FORMAT csv, HEADER true);

-- Primary keys (create their B-tree indexes after the bulk load).
ALTER TABLE region   ADD PRIMARY KEY (r_regionkey);
ALTER TABLE nation   ADD PRIMARY KEY (n_nationkey);
ALTER TABLE part     ADD PRIMARY KEY (p_partkey);
ALTER TABLE supplier ADD PRIMARY KEY (s_suppkey);
ALTER TABLE partsupp ADD PRIMARY KEY (ps_partkey, ps_suppkey);
ALTER TABLE customer ADD PRIMARY KEY (c_custkey);
ALTER TABLE orders   ADD PRIMARY KEY (o_orderkey);
ALTER TABLE lineitem ADD PRIMARY KEY (l_orderkey, l_linenumber);

-- Foreign keys. NOTE: Postgres does not auto-index the referencing column,
-- so orders.o_custkey, lineitem.l_partkey, lineitem.l_suppkey, etc. stay
-- unindexed on purpose (material for the join/index modules).
ALTER TABLE nation   ADD FOREIGN KEY (n_regionkey) REFERENCES region(r_regionkey);
ALTER TABLE supplier ADD FOREIGN KEY (s_nationkey) REFERENCES nation(n_nationkey);
ALTER TABLE customer ADD FOREIGN KEY (c_nationkey) REFERENCES nation(n_nationkey);
ALTER TABLE partsupp ADD FOREIGN KEY (ps_partkey) REFERENCES part(p_partkey);
ALTER TABLE partsupp ADD FOREIGN KEY (ps_suppkey) REFERENCES supplier(s_suppkey);
ALTER TABLE orders   ADD FOREIGN KEY (o_custkey)   REFERENCES customer(c_custkey);
ALTER TABLE lineitem ADD FOREIGN KEY (l_orderkey)  REFERENCES orders(o_orderkey);
ALTER TABLE lineitem ADD FOREIGN KEY (l_partkey, l_suppkey) REFERENCES partsupp(ps_partkey, ps_suppkey);

ANALYZE;

CREATE TABLE lab_meta (key text PRIMARY KEY, value text NOT NULL);
INSERT INTO lab_meta VALUES
  ('sf', '${SF}'),
  ('tpch_loaded_at', now()::text);
SQL

log "Postgres loaded at SF=$SF. Tables:"
psql_run -c "\dt"
