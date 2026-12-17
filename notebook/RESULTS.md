# Lab notebook — predictions & measurements

One row per experiment. Write the **prediction before running**. The gap between prediction and reality is the lesson.

Metric shorthand:
- **PG**: `EXPLAIN (ANALYZE, BUFFERS)` — plan nodes, est vs actual rows, loops, `Buffers: shared hit/read`, execution time, rows removed by filter.
- **DuckDB**: `EXPLAIN ANALYZE` — operator, rows/bytes scanned, filters, time.
- Parquet pruning: files/row groups read (from `parquet_metadata()` / timing / `EXPLAIN ANALYZE`).

| Exp | Prediction | Change made | Before metric | After metric | What actually happened / takeaway |
|---|---|---|---|---|---|
| M0 | Q1 `count(*)` lineitem: full scan, Parallel Seq Scan, ~150k buffers | none — re-ran same query warm (cache test) | cold: 117,064 buffers (116,420 read / 644 hit), 599 ms | warm: 117,064 buffers (116,136 read / 928 hit), 167 ms | Same pages touched; only hit/read split moved. OS page cache served the `read`s, ~3.6× faster. Buffers = page touches, not I/O cost. |
| M0 Q2 | `orders` point lookup: index descent on `orders_pkey`, 1 page → revised to a handful (few B-tree pages + 1 heap page) | none | — | 7 buffers (hit=3 read=4), `I/O Timings: shared read=0.774 ms`, Execution 0.815 ms, est rows 1 = actual 1 | Index scan counts B-tree pages as buffers too: ~7 page touches vs 117k for full `lineitem` scan (~16,000× fewer). `Index Cond` means predicate drove the index descent, not a post-fetch `Filter`. Planning 0.697 ms ≈ Execution 0.815 ms at this size. `read=4` served from OS page cache, not necessarily disk. |
| E1.1 |  |  |  |  |  |
| E1.2 |  |  |  |  |  |
| E1.3 |  |  |  |  |  |
| E2.1 |  |  |  |  |  |
| E2.2 |  |  |  |  |  |
| E3.1 |  |  |  |  |  |
| E3.2 |  |  |  |  |  |
| E3.3 |  |  |  |  |  |
| E3.4 |  |  |  |  |  |
| E4.1 |  |  |  |  |  |
| E4.2 |  |  |  |  |  |
| E4.3 |  |  |  |  |  |
| E5.1 |  |  |  |  |  |
| E5.2 |  |  |  |  |  |
| E5.3 |  |  |  |  |  |
| E5.4 |  |  |  |  |  |
| E6.1 |  |  |  |  |  |
| E6.2 |  |  |  |  |  |
| E6.3 |  |  |  |  |  |
| E6.4 |  |  |  |  |  |
| E7.1 |  |  |  |  |  |
| E7.2 |  |  |  |  |  |
| E7.3 |  |  |  |  |  |
| E7.4 |  |  |  |  |  |
| E7.5 |  |  |  |  |  |
| E8.1 |  |  |  |  |  |
| E8.2 |  |  |  |  |  |
| E9.1 |  |  |  |  |  |
| E9.2 |  |  |  |  |  |
| E9.3 |  |  |  |  |  |
| E9.4 |  |  |  |  |  |
| M10 mystery 1 |  |  |  |  |  |
| M10 mystery 2 |  |  |  |  |  |
| M10 mystery 3 |  |  |  |  |  |
| M10 mystery 4 |  |  |  |  |  |

## Experiment files by module

- **M0**: `sql/rowstore/m0_orientation.sql`, `sql/colstore/m0_orientation.sql`
- **M1**: `m1_e1_aggregate_scan.sql`, `m1_e2_projection.sql`, `m1_e3_count.sql` (rowstore + colstore)
- **M2**: `sql/rowstore/m2_e1_read_plans.sql`, `m2_e2_estimate_lie.sql`
- **M3**: `sql/rowstore/m3_e1_selectivity.sql`, `m3_e2_range_crossover.sql`, `m3_e3_index_blockers.sql`, `m3_e4_index_only.sql`
- **M4**: `sql/rowstore/m4_e1_composite_prefix.sql`, `m4_e2_order_by.sql`, `m4_e3_partial.sql`
- **M5**: `sql/colstore/m5_e1_column_pruning.sql`, `m5_e2_partition_pruning.sql`, `m5_e3_zone_maps.sql`, `m5_e4_cluster_prefix.sql` (+ `m5_e5_bq_later.md`)
- **M6**: `sql/rowstore/m6_e1_partition_key.sql`, `m6_e2_granularity.sql`, `m6_e3_pruning_rules.sql`; `sql/colstore/m6_e4_parquet_pieces.sql`
- **M7**: `sql/rowstore/m7_e1_join_plans.sql`, `m7_e2_join_key_index.sql`, `m7_e3_filter_pushdown.sql`, `m7_e4_grain_fanout.sql`, `m7_e5_bad_estimate.sql`
- **M8**: `sql/colstore/m8_e1_build_side.sql`, `m8_e2_skew.sql` (+ `m8_e3_bq_later.md`)
- **M9**: `m9_e1_hash_aggregate.sql`, `m9_e2_count_distinct.sql`, `m9_e3_rollup.sql`, `m9_e4_agg_before_join.sql` (rowstore + colstore)
- **M10**: `sql/capstone/README.md`, `mystery_pg_1.sql`, `mystery_pg_2.sql`, `mystery_duck_1.sql`, `mystery_duck_2.sql`; solutions in `sql/capstone/solutions/SOLUTIONS.md`

## Scratchpad

### M0 — orientation (Postgres)

**Q1 `SELECT count(*) FROM lineitem;` — cold vs warm re-run**

- **Prediction:** full scan, `Parallel Seq Scan`, reads all pages, ~150k buffers.
  **Actual:** 117,064 total buffers (same order of magnitude), 2 workers / `loops=3`.
  Tree: `Parallel Seq Scan` → `Partial Aggregate` → `Gather` → `Finalize Aggregate`.
- **Cold:** `Buffers: shared hit=644 read=116420`, Execution Time 599.495 ms.
- **Warm (immediately re-run, no change):** `Buffers: shared hit=928 read=116136`,
  Execution Time 167.065 ms.
- **Total buffers identical:** `644 + 116420 = 928 + 116136 = 117,064`. Only the
  hit/read split moved (284 pages became `hit`).
- **Why ~3.6× faster:** `shared_buffers = 128 MB`, `lineitem` heap = 915 MB
  (~117k 8 KB pages). The table cannot stay in `shared_buffers`, so the warm
  run still reports ~116k `read`; those pages are served from the **kernel/OS
  page cache** (RAM) rather than storage. `read` means "not in shared_buffers",
  not necessarily "disk".
- **Q2 point lookup — `SELECT * FROM orders WHERE o_orderkey = 123456;`**
  - **Prediction:** `Index Scan` via PK on one page → revised to a handful of
    pages (B-tree descent pages + heap page).
  - **Plan:** `Index Scan using orders_pkey on orders`,
    `Index Cond: (o_orderkey = 123456)`, `Index Searches: 1`.
    `cost=0.43..8.45 rows=1 width=111` vs `actual time=0.795..0.796 rows=1.00 loops=1`
    (estimate matched: 1 row).
  - **Buffers:** 7 total — `shared hit=3 read=4`.
    `I/O Timings: shared read=0.774 ms`; Execution Time 0.815 ms.
    `Planning Time: 0.697 ms` (Planning Buffers: hit=72 read=2 — separate from execution).
  - **Why 7, not 1:** the B-tree descent reads root/internal/leaf index pages
    (each a buffer access) plus the heap page holding the tuple. Index pages
    count in `Buffers` just like heap pages.
  - **Contrast Q1:** ~117,064 buffers / ~530 ms vs 7 buffers / ~0.8 ms
    (~16,000× fewer pages). Point lookup cost = O(height of B-tree + 1 heap page),
    independent of table size; seq scan cost = O(all pages).
  - **Lesson:** an index replaces "touch every heap page" with "touch a few
    B-tree pages + one heap page". `Index Cond` proves the predicate drove the
    index search; `read` still only means "missed shared_buffers". At this size
    planning is about as expensive as execution.
- **Q3 sizes:** lineitem heap 915 MB / index 180 MB; orders 210 MB / 32 MB;
  customer 28 MB / 3312 kB.
- **Runtime accounting — query side only (assume cold / production scale; ignore warm-cache luck):**

  ```text
  Execution Time ≈ JIT compile + parallel coordination + CPU operators
                   + buffer access/pin + I/O syscall time
  Planning Time  = separate (not inside Execution Time)
  ```

  - `Buffers: shared hit` = page already in PG `shared_buffers` (still costs CPU).
  - `Buffers: shared read` = PG missed `shared_buffers` and called OS `read()`;
    the OS page cache may have served it. **Not a disk-I/O count.**
  - `I/O Timings: shared read=...` (`SET track_io_timing=on`) = time spent in
    those `read()` syscalls. Warm ~115k reads ≈ 2.5 ms; cold ≈ hundreds of ms.
  - Actual storage I/O: `/proc/<backend-pid>/io` `read_bytes` (storage) vs
    `rchar` (includes page cache), or `iostat -x` / `pidstat -d`.
  - CPU/operator work: `Execution Time` minus I/O/JIT; parallel nodes show
    per-loop `actual time` × `loops` (summed CPU across leader + workers).
  - Planned/large-table reality: `lineitem` heap = 915 MB ≫ `shared_buffers`
    = 128 MB, so at scale `read` is mostly real storage I/O. Optimize pages and
    rows touched (plan shape/buffers/rows), not cache warmth.
  - Use `make cold-run FILE=...` for true cold timing (drops OS page cache with
    sudo + restarts Postgres). Repeated same-query warm runs are cache demos,
    not query improvements.
- **Lesson:** Buffer count measures **page touches**, not I/O cost. The same
  scan can touch the same 117,064 pages twice and be ~3.6× faster because the
  OS page cache served them the second time. For before/after experiments,
  compare warm-vs-warm (or cold-vs-cold) and record the `hit/read` split.

### M1 — storage layout

### M2 — reading Postgres plans

### M3 — B-tree indexes & selectivity

### M4 — composite indexes

### M5 — column-store pruning

### M6 — partitioning tradeoffs

### M7 — joins (row store)

### M8 — joins (column store)

### M9 — aggregation & pre-aggregation

### M10 — capstone
