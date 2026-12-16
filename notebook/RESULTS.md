# Lab notebook — predictions & measurements

One row per experiment. Write the **prediction before running**. The gap between prediction and reality is the lesson.

Metric shorthand:
- **PG**: `EXPLAIN (ANALYZE, BUFFERS)` — plan nodes, est vs actual rows, loops, `Buffers: shared hit/read`, execution time, rows removed by filter.
- **DuckDB**: `EXPLAIN ANALYZE` — operator, rows/bytes scanned, filters, time.
- Parquet pruning: files/row groups read (from `parquet_metadata()` / timing / `EXPLAIN ANALYZE`).

| Exp | Prediction | Change made | Before metric | After metric | What actually happened / takeaway |
|---|---|---|---|---|---|
| E1.1 |  |  |  |  |  |
|  |  |  |  |  |  |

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
