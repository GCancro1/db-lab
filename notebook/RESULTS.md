# Lab notebook — predictions & measurements

One row per experiment. Write the **prediction before running**. The gap between prediction and reality is the lesson.

Metric shorthand:
- **PG**: `EXPLAIN (ANALYZE, BUFFERS)` — plan nodes, est vs actual rows, loops, `Buffers: shared hit/read`, execution time, rows removed by filter.
- **DuckDB**: `EXPLAIN ANALYZE` — operator, rows/bytes scanned, filters, time.
- Parquet pruning: files/row groups read (from `parquet_metadata()` / timing / `EXPLAIN ANALYZE`).

| Exp | Prediction | Change made | Before metric | After metric | What actually happened / takeaway |
|---|---|---|---|---|---|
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
