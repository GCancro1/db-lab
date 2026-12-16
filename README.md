# db-lab — row store vs column store query performance lab

Reproducible local sandbox for `~/db-learning-plan.md` (same dataset, TPC-H, in two storage models):

| Lab | Engine | Storage | Notes |
|---|---|---|---|
| Row store | PostgreSQL 18 (rootless Podman) | heap tables + B-tree PKs/FKs | `127.0.0.1:55432`, user/pass/db `dblab` |
| Column store | DuckDB CLI + Parquet variants | columnar in-process DB + Parquet files | `duckdb` package from Arch `extra` |

Everything large is **generated locally**; only scripts/SQL/notes are in git. Clone on any Arch machine and run `make setup`.

## Quickstart

```bash
cd ~/db-lab
make prereqs     # installs podman + duckdb via pacman if missing (asks for sudo)
make setup       # generates TPC-H SF=1, Parquet variants, starts Postgres, loads it, smoke test
```

Then:

```bash
make psql        # psql inside the container
make duckdb      # DuckDB CLI on data/duckdb/tpch_sf1.duckdb
make psql-file FILE=sql/rowstore/example.sql
make duck-file FILE=sql/colstore/example.sql
make run FILE=sql/rowstore/example.sql   # auto pg/duck + saves log under logs/
make cold-run FILE=sql/rowstore/example.sql  # sudo drop OS cache + restart PG, then run
make logs                                 # list saved run logs
make status
make up / make down
```

First `make setup` needs network (pulls `postgres:18-alpine`, downloads the DuckDB `tpch` extension). Measured SF=1 footprint: 1.1 GB CSV + 0.8 GB Parquet + 0.3 GB DuckDB + 2.5 GB Postgres volume (~4.7 GB total). Takes a couple of minutes.

## What gets generated

```
data/
  duckdb/tpch_sf1.duckdb      # all 8 TPC-H tables (DuckDB columnar)
  parquet/sf1/
    lineitem.parquet                      # unsorted single file
    lineitem_sorted_shipdate.parquet      # sorted by l_shipdate (row-group zone maps)
    lineitem_sorted_flag_shipdate.parquet # sorted by (l_returnflag, l_shipdate)
    lineitem_hive/ship_year=.../ship_month=.../*.parquet
  csv/sf1/                    # staging CSVs for the Postgres load
```

Postgres schema = standard TPC-H tables with PKs and FKs. FKs are declared, but referencing columns other than `lineitem.l_orderkey` are **not** indexed (e.g. `orders.o_custkey`) — that's intentional for the join modules.

Row counts at SF=1: `lineitem` 6,001,215 · `orders` 1,500,000 · `partsupp` 800,000 · `part` 200,000 · `customer` 150,000 · `supplier` 10,000 · `nation` 25 · `region` 5.

## Scale

`SF` lives in `config.env` (default 1). To rebuild bigger:

```bash
make clean
make setup SF=3        # or 5; Postgres reloads, DuckDB/Parquet go to data/*/sf3/
```

DuckDB/Parquet files are keyed by SF so several sizes can coexist (`tpch_sf1.duckdb`, `tpch_sf3.duckdb`); Postgres holds one at a time. Experiment SQL should stay SF-agnostic where possible.

## Layout

```
config.env              # SF, port, container/volume/image, credentials
Makefile                # setup / clean / reset / psql / duckdb / status / ...
scripts/
  00_prereqs.sh         # check/install podman, duckdb
  01_gen_duckdb.sh      # TPC-H dbgen into DuckDB
  02_gen_parquet.sh     # sorted/sorted-2col/hive-partitioned Parquet variants
  03_load_postgres.sh   # podman container + CSV export + COPY + constraints
  04_smoke.sh           # row counts DuckDB == Postgres, variants present
  reset.sh
  lib.sh
sql/rowstore/           # module SQL for Postgres
sql/colstore/           # module SQL for DuckDB/Parquet
sql/capstone/           # unlabeled slow queries
notebook/RESULTS.md     # predictions + measurements
```

## Replicating on another machine (laptop ↔ desktop)

1. Get the repo onto the machine (git remote clone, or just `git clone` from wherever you push it).
2. `cd db-lab && make prereqs && make setup`
3. Same TPC-H data, same Postgres image tag, same port. Nothing in `data/` or the container volume is synced; they're rebuilt deterministically.

## Handy direct commands

```bash
# Postgres from the host (if you have a psql client):
PGPASSWORD=dblab psql -h 127.0.0.1 -p 55432 -U dblab -d dblab

# Run a query file non-interactively
make psql-file FILE=sql/rowstore/m3_e2_range_crossover.sql
make duck-file FILE=sql/colstore/m5_e3_zone_maps.sql

# Inspect container logs / remove everything
podman logs dblab-postgres
make clean
```

## Reset / troubleshooting

- `make clean` removes `data/` and the `dblab-postgres` container + `dblab_pgdata` volume.
- `make reset` = clean + setup.
- `FORCE=1 make setup` rebuilds generated data even if markers exist.
- Podman rootless requires `/etc/subuid` + `/etc/subgid` entries for your user and `newuidmap`/`newgidmap` (already standard on Arch). If `podman run` complains about short-name resolution, the image is pinned to `docker.io/library/postgres:18-alpine` in `config.env`.
- Port clash? Change `PG_PORT` in `config.env`.
