# SQL files

Experiment files are added module by module. Convention:

- `rowstore/mN_*.sql` — run with `make psql-file FILE=sql/rowstore/...` (Postgres).
- `colstore/mN_*.sql` — run with `make duck-file FILE=sql/colstore/...` (DuckDB).
- `capstone/` — the unlabeled slow queries for M10.

Each file header carries the loop: **Question → Predict → Run → Observe → Change one thing → Re-run**.

Timing conventions:

- Every Postgres file starts with `\timing on` and
  `SET track_io_timing = on;`; `make psql-file` / `make psql` also inject
  `track_io_timing=on` via `PGOPTIONS`. So every `EXPLAIN (ANALYZE, BUFFERS)`
  prints `I/O Timings: shared read=...` plus `Planning Time` / `Execution Time`.
- `Buffers: shared read` is a `shared_buffers` miss (PG called the OS), not a
  disk-I/O count. Use `make cold-run FILE=...` for cold timings; repeated warm
  runs are cache demos only.
- DuckDB has no `track_io_timing`; rely on `Total Time`, `Data Read/Written`,
  row groups/files scanned and per-operator time. Same cache caveat: `Data Read`
  is logical bytes read through the filesystem, not guaranteed physical disk.
- See `WALKTHROUGH.md` §4 "Where runtime goes: Postgres vs OS".
