# M10 — Solutions & heuristic reality check

Only read after attempting the mystery queries! Numbers below are SF=1
observations; factors may vary slightly by machine but the plan shapes and
ratios should hold.

## Mystery Postgres #1 (`mystery_pg_1.sql`)

**Diagnosis**: `orders.o_custkey` is intentionally unindexed. The query starts
from one customer (`c_custkey = 3451`) and needs that customer's ~41 orders.
With no index, Postgres cannot seek those orders by customer; it scans all of
`orders` in parallel (~26,900 buffers, ~50 ms) even though the result is 41
rows. Bottleneck: **missing FK/join-key index** (selective lookup forced into
unindexed scan).

**One change**:
```sql
CREATE INDEX idx_orders_custkey ON orders(o_custkey);
ANALYZE orders;
```

**Before → after** (approx):
- Nodes: Parallel Seq Scan on orders → Nested Loop + Bitmap Heap/Index Scan on orders.
- Buffers: ~26,900 → ~50 (hit+read).
- Execution time: ~50 ms → ~0.2 ms; rows still 41.

**Lesson**: Hash joins don't need index on join keys, but selective joins
driven from a small outer side do. Index `orders(o_custkey)`; every FK column
that supports lookups/cascades is a candidate.

---

## Mystery Postgres #2 (`mystery_pg_2.sql`)

**Diagnosis**: `lineitem` to `partsupp` joined on `l_partkey = ps_partkey`
only. `partsupp` has 4 rows per part (one per supplier), so each lineitem row
fans out 4×: ~6.0M → ~24.0M joined rows. The plan is a huge Parallel Hash Join
(~24M rows), and the aggregate is wrong: `count(*) = 24,004,860` and revenue
`872,408,895,540` vs the true `6,001,215` rows and `218,102,223,885` revenue.
Bottleneck: **fan-out / wrong join grain** (and a correctness bug hidden as
"slow").

**One change**: join at the intended grain:
```sql
ON l.l_partkey = ps.ps_partkey AND l.l_suppkey = ps.ps_suppkey
```

**Before → after** (approx):
- Joined/aggregated rows: ~24.0M → 6,001,215; revenue distorted 4× → correct.
- Plan: 4× hash-join output → 1:1 join on composite key; time roughly halves
  (~2.9 s → ~1.5 s; more importantly, the answer is right).

**Lesson**: Check uniqueness of join keys before trusting `SUM`/`COUNT`.
Semi-joins (`EXISTS`) or `COUNT(DISTINCT)` can express/repair grain, but the
right fix is usually joining on the full key.

---

## Mystery DuckDB #1 (`mystery_duck_1.sql`)

**Diagnosis**: `lineitem_hive` is Hive-partitioned by `ship_year/ship_month`
(84 files), but the predicate is `strftime(l_shipdate, '%Y-%m') = '1995-03'`,
a function on the date column. DuckDB cannot map the function to partition
values, so it scans all 84 files / 84 row groups and reads ~39 MB (filter
applied per row). Bottleneck: **non-sargable filter blocks partition pruning**.

**One change**: use the partition columns directly (or a raw date range; the
partition-column equality is cheapest):
```sql
WHERE ship_year = 1995 AND ship_month = 3
```

**Before → after** (approx):
- Scanning Files: 84/84 → 1/84 (File Filters populates on `ship_year`/`ship_month`).
- Row Groups Scanned: 84/84 → 1/1.
- Data Read: ~39.2 MB → ~0.5 MB; Total Time ~64 ms → ~7 ms.

**Lesson**: Partition pruning only sees direct comparisons on partition keys.
Rewriting to partition columns (or raw date range) enables file pruning.

---

## Mystery DuckDB #2 (`mystery_duck_2.sql`)

**Diagnosis**: `lineitem_sorted` is clustered by `l_shipdate`, so its Parquet
row-group min/max stats *could* skip to the March 1995 row group. But
`strftime(l_shipdate, '%Y-%m') = '1995-03'` is computed per row, so metadata
cannot evaluate it against row-group min/max; DuckDB scans all 49/49 row
groups (~44 MB) and filters after reading. Bottleneck: **non-sargable predicate
blocks row-group zone-map pruning** (the data layout is fine).

**One change**: rewrite as a raw half-open date range on the clustered column:
```sql
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01'
```

**Before → after** (approx):
- Row Groups Scanned: 49/49 → 1/49.
- Data Read: ~34.4 MB → ~0.96 MB; Total Time ~62 ms → ~5 ms.

**Lesson**: Zone-map pruning (like indexes/partitions) only applies when the
predicate is directly comparable to the stored column stats. Wrapping the
column in a function hides it. Clustering helps only if the predicate can use
the stats.

---

## Heuristic reality check

Judge each statement with evidence from earlier modules:

| Heuristic | Verdict | Evidence |
|---|---|---|
| "Always add an index." | **Fails** | Indexes cost writes/storage; low-selectivity `l_returnflag='N'` index is ignored (M3 E3.3); partial/covering indexes help only targeted predicates (M4 E4.3, M3 E3.4). |
| "Avoid full table scans." | **Almost always false in row stores?** | Full scans are optimal for large fractions of rows: `l_shipdate` 1-year range and full aggregate use Seq Scan (M3 E3.2); hash join scans both sides (M7 E7.1). Use selective predicates/indexes, not scan-avoidance for its own sake. |
| "Selecting fewer columns always makes the query faster." | **Fails in row store, true-ish in column store** | PG reads same heap pages & buffers for `SELECT *` vs 3 cols (M1 E1.2); DuckDB Data Read drops sharply (M1 E1.2, M5 E5.1). |
| "Partition by day for the best pruning." | **Fails** | Finer partitions multiply planning/files/index overhead; 84 monthly vs 7 yearly shows tradeoff (M6 E6.1–E6.2), too many small Parquet files hurt broad scans (M6 E6.4). |
| "An index on the filter column speeds up every filter." | **Fails** | Functions/casts/leading wildcard/collation block B-tree use (M3 E3.3); partial index unusable without its predicate (M4 E4.3); low selectivity ignores index (M3 E3.3). |
| "Sorting the Parquet file helps any filter." | **Fails** | Cluster order prefix matters: sorting by `(returnflag, shipdate)` helps returnflag and combined, but shipdate alone prunes less than globally shipped-sorted (M5 E5.4); function-wrapped predicate prevents stats pruning (M5 E5.3, M10 mystery #2). |
| "Pre-aggregation is always faster." | **Fails** | Rollup helps only recurring fixed-grain queries, loses per-customer detail + freshness, build costs full scan (M9 E9.3); aggregating before join can be *slower* when high-card grouping dominates (PG/DuckDB M9 E9.4). |
| "A bigger index / higher cardinality is always better." | **Fails** | Exact COUNT(DISTINCT) cost scales with distinct cardinality; approx count trades accuracy for speed (M9 E9.2); covering index is larger/slower to write (M3 E3.4); high-card grouping spills (M9 E9.1). |

Success criteria: you can read the plan, explain row-vs-column cost, make one
targeted change, verify with metrics, and name the condition where each
heuristic breaks.
