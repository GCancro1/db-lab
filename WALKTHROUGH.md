# DB Lab — Live Walkthrough & Tutor Guide

This is the “how to actually learn with this repo” file. It is written for two
readers at once:

1. **You**, working through the lab in sittings.
2. **A model/tutor** you paste plans and measurements into, so it can question
   you, correct your mental model, and stop you from jumping to answers.

The lab is not a set of demos to read. It is a set of **predict → run → measure
→ change one thing → re-run** exercises. The learning happens when your
prediction is wrong and you can point to the exact plan line that proves why.

> **Spoiler warning:** the “Facilitator notes” under each module contain
> expected plan shapes and approximate SF=1 numbers. Read those **after** you
> have written your prediction and run the queries, not before.

---

## 1. What is already built

Repo: `~/db-lab` (git repo; large data is generated locally and gitignored).

| Piece | What it is |
|---|---|
| Postgres 18 | rootless Podman container `dblab-postgres`, `127.0.0.1:55432`, user/pass/db `dblab` |
| DuckDB 2.0.1 | `data/duckdb/tpch_sf1.duckdb` |
| Dataset | TPC-H SF=1: `lineitem` 6,001,215 rows; `orders` 1,500,000; `partsupp` 800,000; `part` 200,000; `customer` 150,000 |
| Parquet variants | `data/parquet/sf1/`: unsorted, sorted by shipdate, sorted by `(returnflag, shipdate)`, Hive-partitioned by `ship_year/ship_month` |
| DuckDB views | `lineitem_parquet`, `lineitem_sorted`, `lineitem_flag_sorted`, `lineitem_hive`, plus metadata views |
| SQL | `sql/rowstore/`, `sql/colstore/`, `sql/capstone/` |
| Notebook | `notebook/RESULTS.md` — predictions + before/after metrics |

Commands you will use constantly:

```bash
cd ~/db-lab

make status
make psql
make duckdb

make psql-file FILE=sql/rowstore/m3_e2_range_crossover.sql
make duck-file  FILE=sql/colstore/m5_e3_zone_maps.sql

# Run + save output under logs/ (engine auto-detected from the path)
make run FILE=sql/rowstore/m3_e2_range_crossover.sql
make logs

# True cold run: drop OS page cache (sudo) + restart Postgres, then run+log
make cold-run FILE=sql/rowstore/m3_e2_range_crossover.sql
```

Postgres files print `EXPLAIN (ANALYZE, BUFFERS)` plans. DuckDB files print
`EXPLAIN ANALYZE` plans. Both are verbose; redirect to a log and paste only the
useful lines when talking to a model:

```bash
make psql-file FILE=sql/rowstore/m3_e2_range_crossover.sql 2>&1 | tee /tmp/m3_e2.log
make duck-file  FILE=sql/colstore/m5_e3_zone_maps.sql 2>&1 | tee /tmp/m5_e3.log
```

If your model can read local files, point it at the log path. If it is a web
chat, paste the selected lines described in §4.

---

## 2. How to use a model as a tutor

The model is useful only if you give it a job with constraints. Otherwise it
will happily explain the answer before you have thought.

### 2.1 The model contract (paste this at the start of a session)

```text
You are my database-performance tutor for a hands-on lab at ~/db-lab.

Context:
- Postgres 18 in rootless Podman (row store) and DuckDB 2.0.1 + Parquet
  (column store), TPC-H SF=1.
- The lab follows: predict -> run -> measure -> change one thing -> re-run.
- My metrics:
  Postgres: EXPLAIN (ANALYZE, BUFFERS): node type, est vs actual rows, loops,
  Buffers shared hit/read, Rows Removed by Filter, Planning/Execution Time.
  DuckDB: EXPLAIN ANALYZE: Total Time, Data Read/Written, Row Groups Scanned,
  Total Files Read, Scanning Files/File Filters, operator rows/time.
- The point is for me to build a mental model, not to collect answers.

Rules:
1. Do NOT give me the diagnosis, expected plan, or fix before I have written a
   prediction and pasted evidence.
2. Ask one question at a time. Make me quote the plan line that supports my
   claim.
3. When I am wrong, correct the specific assumption (page cost? selectivity?
   estimate? pruning? join side?) using the numbers I pasted.
4. For fixes, enforce ONE change at a time. Ask for the before/after metric.
5. If I ask for a hint, give a nudge or a question first, not the answer.
6. At the end of each experiment, make me state one sentence I will remember.

Start by asking me which module/experiment I am on and what my prediction is.
```

### 2.2 Hint ladder

Use this when stuck, in this order:

1. “Ask me a question that narrows where I should look in the plan.”
2. “Give me a nudge about which operator/metric to inspect, without naming the
   fix.”
3. “Tell me the concept I am missing, but not the exact SQL.”
4. “Show the fix and make me explain why it works.”
5. Only then: read the module’s facilitator notes / solution.

### 2.3 Correction prompt (use this after a wrong prediction)

```text
My prediction was: <...>.
The actual plan/metric was: <paste key lines>.
My mental model was wrong. Explain the smallest correction to my model, using
only the evidence above. Then ask me one follow-up question to check I got it.
```

### 2.4 Evidence extraction

If output is huge, paste only these lines.

Postgres:

```bash
grep -E 'QUERY PLAN|Scan|Join|Aggregate|Sort|Group|Hash|Nested|Execution Time|Planning Time|Buffers: shared|rows=|Index Cond|Filter|Heap Fetches|Batches|Memory|Disk' /tmp/experiment.log
```

DuckDB:

```bash
grep -E 'Total Time|Data Read|Data Written|Row Groups Scanned|Total Files Read|Scanning Files|File Filters|Filters:|Table Scan|Hash|Group|Aggregate|Join|rows' /tmp/experiment.log
```

Do not paste an entire 84-partition plan unless the question is specifically
about planning overhead. Summarise: “84 children, Planning Time X, Execution Y”.

---

## 3. The loop you repeat every experiment

1. **Read the file header only.** It contains Question / Predict / Metric /
   Lesson prompts.
2. **Write a prediction in `notebook/RESULTS.md` before running.** Include:
   - expected scan/join/aggregate node,
   - expected rough metric (buffers or Data Read),
   - which query should win and by roughly what factor.
3. **Run the file.**
4. **Extract evidence**: which operator touched the most rows/bytes/pages?
   What was the estimate vs actual? Which predicate/filter was applied where?
5. **Say the lesson out loud** in one sentence. If you cannot, you are not done.
6. **Change exactly one thing** (predicate, index, layout, memory, join order)
   and re-run. Record before/after in the notebook.

### A good notebook entry

```text
E3.2 range crossover — prediction: month uses bitmap, year uses seq scan.
Before: 1 month: Bitmap Heap, ~42k buffers, 115 ms.
After: 1 year: Parallel Seq Scan, ~115k buffers, 262 ms.
Why: matched rows crossed the point where random heap fetches cost more than a
sequential scan. Crossover is cost-based, not a fixed percentage.
```

---

## 4. Reading the two plan formats

### Postgres — `EXPLAIN (ANALYZE, BUFFERS)`

Read in this order:

1. **Node type and children**: what is the outermost operation? Where does the
   work happen?
2. **`cost=... rows=... width=...`**: planner estimate *before* execution.
3. **`actual time=... rows=... loops=...`**: real rows/time. `loops` multiplies
   the work of an inner node.
4. **`Buffers: shared hit/read`**: pages actually touched. `read` is physical
   I/O; `hit` is cache. This is your row-store “bytes read”.
5. **`Rows Removed by Filter`**: work done and discarded.
6. **`Index Cond` vs `Filter`**: was the predicate used for the index seek, or
   applied after fetching?
7. **`Heap Fetches`** on Index Only Scan: visibility-map health.
8. **`Batches`, `Memory Usage`, `Disk Usage`, temp read/written**: hash/sort
   spill.
9. **`Planning Time` vs `Execution Time`**: important for partition/file
   granularity experiments.

### DuckDB — `EXPLAIN ANALYZE`

Read in this order:

1. **Summary**: `Total Time`, `Data Read`, `Data Written`.
2. **Table Scan**: `Row Groups Scanned`, `Total Files Read`,
   `Scanning Files`, `File Filters`, `Filters`, projections.
3. **Operator tree**: where rows explode or shrink; join/aggregate operator
   type; per-operator time.
4. **`Data Read`**: bytes actually read from Parquet. This is your column-store
   “pages”.
5. **`Data Written`**: spill/output; if > 0 during a low `memory_limit`, that is
   spilling.
6. **`Row Groups Scanned: 1 / 49`**: zone-map/partition pruning evidence.

Useful DuckDB metadata:

```sql
SELECT * FROM lineitem_sorted_meta
WHERE path_in_schema = 'l_shipdate'
ORDER BY CAST(row_group_id AS INT) LIMIT 5;

SELECT * FROM lineitem_hive_files LIMIT 5;
```

### Where runtime goes: Postgres vs OS

`Buffers: read` is **not** a physical-disk count. Separate the layers:

| Layer | Field | Meaning |
|---|---|---|
| Planner estimate | `cost=...` | arbitrary units, not milliseconds |
| Planning | `Planning Time` | parse/plan; reported separately from execution |
| Wall execution | `Execution Time` | everything during execution |
| PG buffer cache | `Buffers: shared hit` | page found in `shared_buffers` |
| PG buffer miss | `Buffers: shared read` | not in `shared_buffers`; PG called OS `read()` — OS page cache may serve it |
| OS read syscalls | `I/O Timings: shared read=...` (`SET track_io_timing=on`) | time inside `read()` calls; includes page-cache copy and any disk wait |
| Actual storage I/O | `/proc/<backend-pid>/io` `read_bytes`; `iostat -x`; `pidstat -d` | bytes that reached storage (`rchar` includes page-cache reads) |
| CPU / operators | `Execution Time` minus I/O/JIT; node `actual time × loops` | tuple processing, aggregate, buffer lookup/pin, parallel coordination |
| JIT | `JIT: ... Total` | compilation (printed separately; included in Execution Time) |
| Parallelism | `Workers Launched`, `loops` | wall-clock vs summed CPU work across workers |

Accounting:

```text
Execution Time ≈ JIT + parallel coordination + CPU operators
                 + buffer access + I/O syscall time
Planning Time  = reported separately (not in Execution Time)
```

At production scale the table is much larger than `shared_buffers` (and often
larger than RAM page cache), so `read` mostly means real storage I/O. Optimize
the query side by touching fewer pages/rows — index, partition pruning, join
order, projection — not by hoping the cache is warm.

For this lab:

- Every Postgres file starts with `\timing on` + `SET track_io_timing = on;`,
  and `make psql-file`/`make psql` also inject `track_io_timing=on` via
  `PGOPTIONS`, so `I/O Timings` always prints.
- DuckDB has no `track_io_timing`: use `Total Time`, `Data Read/Written`,
  `Row Groups Scanned`, `Total Files Read` and per-operator time. `Data Read`
  is logical bytes read through the filesystem (may be OS-cached), not a
  guaranteed physical-disk count.
- Compare plan shape, rows, loops, total buffers, `I/O Timings`, and `Data Read`.
- A same-plan speedup with the **same total buffers** where only `hit/read`
  moves is OS caching, not a query improvement. Use it only as the cache lesson.
- `make cold-run FILE=...` drops OS page caches (asks for sudo; affects the
  whole machine) and restarts Postgres before `make run`, for cold timings.
- Restarting the container alone clears `shared_buffers` but **not** the host
  OS page cache.

### Visualizing plans (when trees get big)

Raw terminal plans are the **source of truth** — keep reading them for exact
evidence (`loops`, `Buffers`, `I/O Timings`, `Filter`/`Index Cond`, spill).
Use a graph visualizer for orientation on complex trees (wide joins, 84
partition children): widest/deepest node, highest self-time node, estimate vs
actual divergence, repeated branches.

**Postgres — PEV2 / depesz**
- Generate JSON: `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT ...;`
- Paste into https://explain.dalibo.com/ (interactive tree, per-node details,
  expensive-node highlighting) or use the **single-file local PEV2 HTML**
  release for sensitive plans (no upload).
- https://explain.depesz.com/ accepts plain text plans and computes
  self/exclusive time.

**DuckDB — DuckDB Explain Visualizer** (PEV2 fork for DuckDB)
- Get JSON profiling output:
  ```sql
  PRAGMA enable_profiling = 'json';
  PRAGMA profiling_output = '/tmp/plan.json';
  SELECT ...;
  ```
  or `EXPLAIN (ANALYZE, FORMAT JSON) SELECT ...;`
- Paste into https://db.cs.uni-tuebingen.de/explain (or download the local
  version).
- `harlequin` (installed) is useful for TUI browsing/results, not plan graphs.

**Neovim**
- No mature Postgres/DuckDB plan-graph plugin in the current config:
  `dadbod` runs queries (`:DBUI`), `sqls` completes, `markview` renders docs,
  none draw plans.
- Practical workflow: keep raw text plans in Neovim; for JSON plans save to a
  `.json` buffer and fold nodes with Treesitter JSON + `:set foldmethod=expr`
  (or pipe through `jq`).
- Optional browser helper: `pev2-cli` (`npm install -g pev2-cli`), not
  installed by default.

**Lab caveat:** generating `FORMAT JSON` with `ANALYZE` executes the query and
may warm caches. Use visualizers to understand **plan shape/relative node
cost**; record raw plan metrics from `make cold-run` for timing comparisons.

---

## 5. Suggested schedule

Do not do all modules in one sitting. Each block below is a natural stopping
point.

| Sitting | Modules | Time | Goal |
|---|---|---|---|
| 1 | M0, M1 | 60–75 min | Orientation + row vs column cost |
| 2 | M2, M3 | 90–120 min | Read plans + B-tree selectivity/crossover |
| 3 | M4 | 45–60 min | Composite indexes, order, partial/covering |
| 4 | M5 | 60–75 min | Column pruning, partitions, zone maps, cluster order |
| 5 | M6, M7 | 105–120 min | Partition tradeoffs + joins |
| 6 | M8, M9 | 75–90 min | Column joins/skew + aggregation/pre-aggregation |
| 7 | M10 | 60–90 min | Cold diagnosis + heuristic reality check |

At the start of each sitting, ask the model:

```text
I am starting sitting <N>: modules <...>. Read ~/db-lab/WALKTHROUGH.md if you
can. Use the model contract. Ask me for my first prediction before explaining
anything.
```

---

## 6. Module walkthroughs

Each module has:
- **Files** to run,
- **Before you run** (what to tell the model / what to predict),
- **Facilitator notes** (expected observations; read after predicting),
- **Exit check** (you are done when you can answer these).

### M0 — Orientation: what is the engine charging me for?

**Files**

```bash
make psql-file FILE=sql/rowstore/m0_orientation.sql
make duck-file  FILE=sql/colstore/m0_orientation.sql
```

**Before you run**

- Predict which query touches more buffers in Postgres: full `lineitem` count
  vs one `orders` row.
- Predict what DuckDB reports instead of buffers.
- Predict whether DuckDB `count(*)` reads the table rows.

**Facilitator notes (after predicting)**

- Postgres full aggregate ≈ 115k buffers / several hundred ms; point lookup
  ≈ 7 buffers / ~2 ms. Cost is dominated by heap pages.
- DuckDB reports `Total Time` + `Data Read`; `count(*)` can be answered from
  Parquet metadata with almost no data read.
- The row-store unit is the 8 KB page; the column-store unit is the column
  chunk / row group.
- With `track_io_timing=on`, `EXPLAIN` adds `I/O Timings: shared read=...`:
  warm ~115k `read`s can take ~2.5 ms (OS page cache); cold they cost far more.
  The rest of `Execution Time` is CPU/buffer/parallel/JIT work.

**Exit check**

- [ ] Can explain why “cost” ≠ “time”.
- [ ] Can point to the field where each engine reports actual work.
- [ ] Can say what `Buffers` and `Data Read` measure.
- [ ] Can separate PG `shared_buffers` hit/read from OS page cache vs storage.

---

### M1 — Storage layout: row vs column in practice

**Files**

```bash
make psql-file FILE=sql/rowstore/m1_e1_aggregate_scan.sql
make psql-file FILE=sql/rowstore/m1_e2_projection.sql
make psql-file FILE=sql/rowstore/m1_e3_count.sql

make duck-file FILE=sql/colstore/m1_e1_aggregate_scan.sql
make duck-file FILE=sql/colstore/m1_e2_projection.sql
make duck-file FILE=sql/colstore/m1_e3_count.sql
```

**Before you run**

- Which store’s cost changes when you go from `SELECT *` to 3 columns?
- Does `count(col)` read less than `count(*)` in Postgres? In DuckDB?
- Which store reads whole rows, and which reads only selected columns?

**Facilitator notes (after predicting)**

- Postgres: `SELECT *` vs 3 columns touches essentially the same heap pages
  (~115k buffers). Fewer columns only reduce tuple width/output, not page reads.
- DuckDB: `SELECT *` reads ~205 MB; 3 narrow columns read tens of MB; 2 columns
  less still. Row groups scanned stays 49/49 because no predicate prunes.
- DuckDB `count(*)` and often `count(comment)` use metadata/null counts and read
  almost nothing; `sum(col)` reads that column’s chunks.
- Postgres: `count(*)`, `count(col)`, `sum(col)` all scan the same heap pages.

**Exit check**

- [ ] Can explain “column pruning” without saying “index”.
- [ ] Can explain why a row store pays per page even when selecting 2 columns.
- [ ] Can predict which engine benefits from a covering index instead.

---

### M2 — Reading Postgres plans fluently

**Files**

```bash
make psql-file FILE=sql/rowstore/m2_e1_read_plans.sql
make psql-file FILE=sql/rowstore/m2_e2_estimate_lie.sql
```

**Before you run**

- For each of the five plans in E2.1: predict scan type, join type, rough
  buffer count.
- For E2.2: predict whether `extract(year FROM l_shipdate) = 1995` gets an
  accurate row estimate, and whether `ANALYZE` fixes it.
- Predict what happens with correlated `l_returnflag`/`l_linestatus`.

**Facilitator notes (after predicting)**

- `extract(year ...)` is non-sargable: the planner applies a generic
  selectivity (~0.5%), not the real ~15% of rows. `ANALYZE` does not fix the
  expression; rewriting to a half-open date range does.
- Extended statistics (`CREATE STATISTICS ... (dependencies)`) helps correlated
  column estimates, but may still not be exact; the lesson is to notice the
  correlation, not to expect magic.
- A node whose `actual rows` ≫ `estimated rows` is a suspect; downstream join
  choices inherit the error.

**Exit check**

- [ ] Can read `loops`, inclusive vs self time, and `Buffers`.
- [ ] Can spot an estimate lie and say what plan choice it drives.
- [ ] Can rewrite a function predicate into a range predicate.

---

### M3 — B-tree indexes & selectivity

**Files**

```bash
make psql-file FILE=sql/rowstore/m3_e1_selectivity.sql
make psql-file FILE=sql/rowstore/m3_e2_range_crossover.sql
make psql-file FILE=sql/rowstore/m3_e3_index_blockers.sql
make psql-file FILE=sql/rowstore/m3_e4_index_only.sql
```

**Before you run**

- E3.1: which filters are indexed? Which force a seq scan?
- E3.2: predict where the planner switches Index/Bitmap → Seq Scan for 1 day,
  1 month, 1 quarter, 1 year, full table.
- E3.3: which of these block the index: function, cast, low selectivity,
  leading wildcard, collation mismatch?
- E3.4: when can an index answer without the heap? What does `VACUUM` change?

**Facilitator notes (after predicting)**

- Point lookup: ~7 buffers / ~2 ms. Unindexed `o_custkey`/`l_partkey`: full
  parallel scan, ~26k–115k buffers, ~100–220 ms.
- Range crossover with `idx_lineitem_shipdate`: 1 day ~2.5k buffers/10 ms;
  1 month ~42k/115–195 ms; 1 quarter ~67k/174 ms; 1 year switches to Parallel
  Seq Scan ~115k/262 ms; full ~500 ms. The crossover is cost-based.
- Blockers: `date_trunc(...)`, `::text LIKE`, low-cardinality
  `l_returnflag='N'` (index ignored), leading `%wildcard`. Rewriting to a raw
  range works. An expression index must match the expression exactly.
- Collation: in this DB (`en_US.utf8`), prefix `LIKE` uses the B-tree prefix
  optimization only with a `COLLATE "C"` index. A default-collation index on
  `c_name` is ignored for prefix `LIKE`.
- Covering index: plain `(l_shipdate)` + SUM = Bitmap Heap ~42k buffers/142 ms;
  `(l_shipdate) INCLUDE (l_extendedprice,l_discount)` = Index Only Scan ~490
  buffers/18 ms, Heap Fetches 0. An `UPDATE` dirties pages → 154k heap fetches
  / ~1.17 s until `VACUUM` restores the visibility map (~20 ms).
- PG 18 caveat: B-tree **skip scan** can use a composite index for a
  second-column-only predicate, but it scans many leaf pages; it is not as good
  as a correctly ordered index.

**Exit check**

- [ ] Can predict index vs seq scan from selectivity and predicate shape.
- [ ] Can name five things that block a B-tree index.
- [ ] Can explain index-only scans and the visibility map.
- [ ] Can explain why `count(*)` may use an index-only scan while a SUM does not.

---

### M4 — Composite indexes & column order

**Files**

```bash
make psql-file FILE=sql/rowstore/m4_e1_composite_prefix.sql
make psql-file FILE=sql/rowstore/m4_e2_order_by.sql
make psql-file FILE=sql/rowstore/m4_e3_partial.sql
```

**Before you run**

- E4.1: with `(o_custkey, o_orderdate)`, which of these use the index well:
  leftmost only, second only, both equality, equality + range?
- E4.2: will `ORDER BY o_orderdate DESC LIMIT 10` need a Sort? What if the
  index is reversed? What if you use two single-column indexes?
- E4.3: when is a partial index useful, and when is it unusable?

**Facilitator notes (after predicting)**

- Leftmost equality: ~4 buffers / 0.08 ms. Both equality: ~4 buffers /
  0.02 ms. Equality + range: ~8 buffers / 0.02 ms.
- Second column only: PG 18 skip scan scans ~4,097 buffers / ~37 ms on
  `(custkey, orderdate)`. Reversed index `(orderdate, custkey)` gives ~56
  buffers / ~1.7 ms for the same month range.
- ORDER BY: proper `(custkey, orderdate)` gives Index Scan Backward, no Sort,
  ~13 buffers / 0.11 ms. Reversed index still avoids a Sort but scans ~1,276
  buffers / ~1.8 ms for the same 10 rows. Two single-column indexes use
  Bitmap + top-N Sort.
- Partial index on `WHERE o_orderstatus='P'`: matching query = Index Only Scan
  ~35 buffers / ~2.7 ms vs Seq Scan ~26,900 buffers / ~59 ms. Without the
  status predicate the partial index cannot be used.

**Exit check**

- [ ] Can state the leftmost-prefix rule and “equality first, range last”.
- [ ] Can explain why index order is also a sort order.
- [ ] Can explain partial-index applicability and size/maintenance tradeoff.

---

### M5 — Column-store pruning (DuckDB)

**Files**

```bash
make duck-file FILE=sql/colstore/m5_e1_column_pruning.sql
make duck-file FILE=sql/colstore/m5_e2_partition_pruning.sql
make duck-file FILE=sql/colstore/m5_e3_zone_maps.sql
make duck-file FILE=sql/colstore/m5_e4_cluster_prefix.sql
```

**Before you run**

- E5.1: which columns are physically largest? Does projection change row groups
  scanned?
- E5.2: which predicates prune the 84 Hive files: partition columns directly,
  date range, non-partition column, `strftime(...)`?
- E5.3: why does the same date range scan 49/49 row groups unsorted but 1/49
  sorted?
- E5.4: sorting by `(returnflag, shipdate)` — which filters prune well, and
  which lose global pruning?

**Facilitator notes (after predicting)**

- Column sizes: `l_comment` dominates. `SELECT *` reads ~205 MB; 3 narrow
  columns tens of MB. Row groups scanned unchanged (49/49) without a predicate.
- Hive direct partition `ship_year=1995 AND ship_month=3`: `Scanning Files:
  1/84`, ~475 kB, ~9 ms.
- Two partition years: 24/84 files, ~10.7 MB, ~14 ms.
- Raw `l_shipdate` range: opens 84 files’ metadata, but row-group stats prune
  to `Row Groups Scanned: 1/84`; ~1.8 MB, ~20 ms. Partition filter is cheaper
  because it avoids opening all files.
- Non-partition `l_returnflag='R'`: all 84 files, 42/84 row groups, ~4 MB.
- `strftime(l_shipdate, '%Y-%m')='1995-03'`: all 84 files / 84 row groups,
  ~39 MB, ~55 ms — function hides the predicate from metadata.
- Zone maps: unsorted file row groups each span 1992–1998 → 49/49; sorted file
  row groups have narrow date ranges → 1/49, ~1 MB, ~7 ms.
- Cluster prefix: flag-sorted file `WHERE returnflag='R'` scans 13/49 groups,
  ~1.4 MB; `WHERE shipdate month` alone scans 4/49 (one per flag block);
  `WHERE returnflag='R' AND shipdate month` scans 3/49, 39,040 rows. Globally
  shipdate-sorted file scans 1/49 for the date alone.

**Exit check**

- [ ] Can explain partition pruning vs row-group zone maps.
- [ ] Can name why a function/cast blocks pruning.
- [ ] Can explain leftmost-prefix behavior for cluster/sort order.
- [ ] Can decide when many small files help and when they hurt.

---

### M6 — Partitioning tradeoffs

**Files**

```bash
make psql-file FILE=sql/rowstore/m6_e1_partition_key.sql
make psql-file FILE=sql/rowstore/m6_e2_granularity.sql
make psql-file FILE=sql/rowstore/m6_e3_pruning_rules.sql
make duck-file  FILE=sql/colstore/m6_e4_parquet_pieces.sql
```

**Before you run**

- E6.1: what changes for a partition-key query vs a non-key query?
- E6.2: monthly (84) vs yearly (7): who prunes better, who plans cheaper?
- E6.3: which predicates prune? What does a generic prepared plan do?
- E6.4: one big Parquet file vs 84 monthly files: selective query vs full scan?

**Facilitator notes (after predicting)**

- Base `orders` March 1995: ~26,900 buffers / ~36 ms. Monthly-partitioned same
  range: one child, ~346 buffers / ~2 ms, planning ~0.9 ms.
- Non-key `o_custkey` on monthly partitions: Append over all 84, ~74 ms vs
  ~36 ms base; planning/append overhead with no pruning.
- Monthly vs yearly for the same month: monthly scans ~19k rows (~2 ms);
  yearly scans ~214k rows (~10 ms). Monthly planning is a bit higher.
- `date_trunc('month', o_orderdate)=...`: all 84 partitions (planning ~3 ms,
  execution ~130 ms). Rewrite to range: one partition.
- Generic prepared plan: `Subplans Removed: 83` → runtime pruning still works.
- Parquet: 84 monthly files, selective month = 1/84 files, ~0.5 MB vs one
  unsorted file scanning 49/49 groups, ~44 MB. Full scan: one file ~16 ms /
  ~31 MB vs 84 files ~29 ms / ~32 MB — many small pieces add overhead.

**Exit check**

- [ ] Can explain why partitioning is not an index.
- [ ] Can explain granularity tradeoffs (pruning vs planning/file overhead).
- [ ] Can explain plan-time vs runtime pruning.
- [ ] Can map the same tradeoff to Parquet files.

---

### M7 — Joins: strategies, keys, grain, estimates

**Files**

```bash
make psql-file FILE=sql/rowstore/m7_e1_join_plans.sql
make psql-file FILE=sql/rowstore/m7_e2_join_key_index.sql
make psql-file FILE=sql/rowstore/m7_e3_filter_pushdown.sql
make psql-file FILE=sql/rowstore/m7_e4_grain_fanout.sql
make psql-file FILE=sql/rowstore/m7_e5_bad_estimate.sql
```

**Before you run**

- E7.1: predict Nested Loop / Hash / Merge for each shape; predict what low
  `work_mem` does.
- E7.2: does a hash join need an index on the join key? What about a nested
  loop driven from one customer?
- E7.3: will the planner push filters below the join? Does `MATERIALIZED`
  change the shape?
- E7.4: `lineitem` joins `partsupp` on partkey only — how many rows out? What
  happens to SUM?
- E7.5: `extract(year FROM o_orderdate)=1995` — how wrong is the estimate, and
  which join strategy does it cause?

**Facilitator notes (after predicting)**

- Selective lookup: Nested Loop + Index Scans, ~0.5 ms.
- `lineitem` ⋈ `orders` count: Parallel Hash Join ~1.1 s, temp written ~25 MB;
  `work_mem=1MB` → more batches/spill; `enable_hashjoin=off` → Merge Join over
  PK-ordered Index Only Scans ~0.5 s.
- Missing `orders.o_custkey` index: ~26,900 buffers / ~51 ms for 41 rows.
  Add index: ~50 buffers / ~0.2 ms.
- Filter pushdown: outer WHERE vs filtered derived tables produce essentially
  the same plan; `MATERIALIZED` CTE is a fence and changes shape/timing.
- Fan-out: `lineitem` ⋈ `partsupp` on partkey only = 24,004,860 rows and
  revenue 872.4B vs true 6,001,215 rows / 218.1B. Composite key fixes grain;
  `EXISTS` returns each part once; `COUNT(DISTINCT)` dedupes after the work.
- Bad estimate: `extract(year ...)` estimates ~12.5k joined rows vs ~914k
  actual, NLJ with ~228k inner index loops, ~550 ms. Range rewrite gives an
  accurate estimate and a Parallel Hash Join, ~480 ms. The improvement is
  modest here because the lineitem scan dominates; the important lesson is the
  estimate/strategy mechanism, not a huge speedup.

**Exit check**

- [ ] Can choose join strategy from input sizes, indexes, sort order, memory.
- [ ] Can explain when a join key needs an index and when it does not.
- [ ] Can prove pushdown from predicate placement in the plan.
- [ ] Can check join grain and detect fan-out before trusting aggregates.
- [ ] Can connect estimate errors to join strategy.

---

### M8 — Column-store joins: build side & skew

**Files**

```bash
make duck-file FILE=sql/colstore/m8_e1_build_side.sql
make duck-file FILE=sql/colstore/m8_e2_skew.sql
```

**Before you run**

- E8.1: which side of the hash join is the build side? What happens when the
  build side becomes 6M keys? What does `memory_limit=32MB` do?
- E8.2: predict 1-thread vs 12-thread timings for uniform vs 40%-hot-key data.
  Will the hot key dominate in single-node DuckDB?

**Facilitator notes (after predicting)**

- `lineitem` (6M) ⋈ `orders` (1.5M): right/orders is the smaller build side;
  ~0.09 s, ~11 MB Data Read.
- Join to synthetic 6M-key dimension: build side 6M, ~0.15 s, Hash Join
  operator ~1.37 s internal; still fits default memory.
- `memory_limit=32MB`, 2 threads, `preserve_insertion_order=false`:
  `Data Written ~80 MB`, Total Time ~0.26 s — spill evidence.
- Skew: 20M-row fact, 40% key=1. At 1 thread uniform ~0.057 s, skewed ~0.056 s;
  at 12 threads both ~0.015 s. DuckDB’s morsel-driven single-node join does
  **not** show the classic one-hot-key slowdown here; the tiny build table fits
  and probe input is parallelized. The lesson is that distributed shuffle skew
  is a different failure mode; measure, don’t assume.

**Exit check**

- [ ] Can identify build vs probe side and why size matters.
- [ ] Can force/observe spilling with `memory_limit` + `temp_directory`.
- [ ] Can explain why this skew test may not degrade DuckDB, and what would in a
      distributed engine.

---

### M9 — Aggregation & pre-aggregation

**Files**

```bash
make psql-file FILE=sql/rowstore/m9_e1_hash_aggregate.sql
make psql-file FILE=sql/rowstore/m9_e2_count_distinct.sql
make psql-file FILE=sql/rowstore/m9_e3_rollup.sql
make psql-file FILE=sql/rowstore/m9_e4_agg_before_join.sql

make duck-file FILE=sql/colstore/m9_e1_hash_aggregate.sql
make duck-file FILE=sql/colstore/m9_e2_count_distinct.sql
make duck-file FILE=sql/colstore/m9_e3_rollup.sql
make duck-file FILE=sql/colstore/m9_e4_agg_before_join.sql
```

**Before you run**

- E9.1: how does group cardinality change memory/spill?
- E9.2: exact vs approximate distinct count: speed, memory, error?
- E9.3: how much does a monthly rollup save, and what can it not answer?
- E9.4: does aggregating before the join shrink enough to win?

**Facilitator notes (after predicting)**

- Postgres low-card group (4 groups): ~32 kB hash, no spill. High-card
  `l_partkey` (200k groups): with `work_mem=1MB`, Batches 5, disk ~28 MB.
  `l_orderkey` (1.5M groups) spills more.
- DuckDB low-card: Perfect Hash Group By, ~4.4 MB Data Read, ~0.015 s.
  `l_partkey`: 200k groups, ~18.3 MB, ~0.07 s. `l_orderkey`: 1.5M groups,
  ~5.5 MB, ~0.034 s. With `memory_limit=32MB`, high-card spills (`Data
  Written > 0`).
- Exact vs approx (DuckDB): exact partkey 200,000 vs approx 195,166; exact
  orderkey 1,500,000 vs approx 1,504,932. Approx reads the same column bytes
  but avoids per-distinct state; faster.
- Rollup: monthly_sales ~100 rows. Base 1997 query scans 6M rows/several
  columns; rollup query touches ~100 rows. Build cost is one full scan.
  Per-customer breakdown still needs the base tables.
- Pre-aggregate before join: Postgres ~1.5 s join-first vs ~2.6 s
  materialized-preagg (high-card grouping + spill); DuckDB ~0.047 s join-first
  vs ~0.107 s preagg. **Pre-aggregation can be slower**; measure.

**Exit check**

- [ ] Can predict hash-aggregate spill from group cardinality.
- [ ] Can explain exact vs approximate distinct tradeoff.
- [ ] Can decide whether a rollup is worth it, including freshness/flexibility.
- [ ] Can test “aggregate before join” instead of assuming it wins.

---

### M10 — Capstone: diagnose cold

**Files**

```bash
make psql-file FILE=sql/capstone/mystery_pg_1.sql
make psql-file FILE=sql/capstone/mystery_pg_2.sql
make duck-file  FILE=sql/capstone/mystery_duck_1.sql
make duck-file  FILE=sql/capstone/mystery_duck_2.sql
```

**Protocol**

1. Do **not** read `sql/capstone/solutions/SOLUTIONS.md` yet.
2. For each mystery, write a diagnosis before changing anything:
   - Which operator reads the most rows/bytes/time?
   - Is the estimate wrong?
   - Could an index/pruning apply? Is the predicate prune-friendly?
   - Bottleneck category: unpruned scan, non-sargable filter, join strategy,
     skew, spill, fan-out/wrong grain, low-selectivity index.
3. Ask the model to challenge your diagnosis:
   ```text
   Here is my diagnosis and the plan lines. Do not give me the fix. Ask me
   which evidence supports my bottleneck category and which line contradicts it.
   ```
4. Make **one** change. Re-run. Record before/after metric.
5. Only then compare with `SOLUTIONS.md`.

**Facilitator notes (after attempting)**

- Mystery PG 1: missing index on `orders.o_custkey`; ~27k buffers / ~40 ms →
  ~50 buffers / ~0.25 ms after `CREATE INDEX`.
- Mystery PG 2: fan-out on partkey-only join; 24.0M rows and 4× revenue;
  composite key fixes grain, ~2.9 s → ~1.5 s plus correctness.
- Mystery Duck 1: `strftime` blocks Hive partition pruning; 84/84 files,
  ~39 MB → 1/84 files, ~0.5 MB with direct `ship_year/ship_month`.
- Mystery Duck 2: `strftime` blocks zone-map pruning on sorted file; 49/49 row
  groups, ~34 MB → 1/49, ~1 MB with a raw date range.

Then complete the heuristic reality-check table in `SOLUTIONS.md`: for each
“always/never” heuristic, cite the experiment where it fails.

**Exit check**

- [ ] Can diagnose all four cold, with plan evidence.
- [ ] Can make one targeted change and verify it.
- [ ] Can state when each common heuristic fails.

---

## 7. Notebook discipline

Use `notebook/RESULTS.md` as the single source of truth. For every experiment:

- Write the prediction **before** running.
- Record the metric that actually changed (not just wall-clock).
- Write the “what I will remember” sentence.
- If a prediction was wrong, write the corrected rule, not just “it was faster”.

Example wrong-prediction correction:

```text
I predicted SELECT * would touch more Postgres pages than 3 columns.
Wrong: buffers were ~the same. Correction: Postgres reads heap pages, and all
columns live in the same rows/pages; projection only reduces tuple width and
network output. Column pruning is a column-store property, or requires a
covering index in Postgres.
```

---

## 8. Resetting / troubleshooting

Most experiment files are idempotent and clean up their indexes/tables at the
end. If you stop one midway, rerun it from the start or check for leftovers.

```bash
# Is the container up?
make status
make up

# Postgres indexes/tables (baseline should be only *_pkey + lab_meta)
podman exec -i dblab-postgres psql -U dblab -d dblab -c "\di"
podman exec -i dblab-postgres psql -U dblab -d dblab -c "\dt"

# DuckDB views / smoke test
make smoke

# Full rebuild (deletes generated data + PG volume; expensive)
make clean
make setup
```

Common issues:

- **Port 55432 already in use**: change `PG_PORT` in `config.env`, then
  `make reset`.
- **DuckDB says `Cannot switch temporary directory after ... used`**: set
  `temp_directory` at the start of the session, before temp tables/spills. The
  provided M8/M9 files already do this.
- **Huge plan output**: redirect to `/tmp/...log` and grep the key lines
  (§2.4). Do not paste 84 partition scans into a chat.
- **Unexpected leftover index/table**: check `\di` / `\dt`; the baseline has
  only PK indexes and the eight TPC-H tables + `lab_meta`.
- **Model gives the answer too early**: restate the model contract and say
  “ask me for my prediction first”.

---

## 9. Copy-paste prompts

### Session opener

```text
I'm working in ~/db-lab. Read WALKTHROUGH.md and the experiment file I name.
Use the model contract in §2.1. I will give my prediction first. Do not reveal
the expected plan or fix before that.
```

### Per-experiment opener

```text
Experiment: <M# E#.#>, file: <path>.
My prediction: <plan shape / which query wins / rough metric>.
I have not run it yet. Ask me one clarifying question about my prediction, then
tell me to run it.
```

### After running

```text
I ran it. Key evidence:
<paste selected plan lines>
What is the single most important thing this evidence says? Ask me to state it
before you confirm/correct.
```

### Hint request

```text
I'm stuck. Give me a nudge, not the answer: which operator or metric should I
inspect next, and what question should I be asking about it?
```

### Correction

```text
My prediction was <...>; actual was <...>. Correct the smallest wrong
assumption in my mental model using the evidence. Then ask me one follow-up
question to verify I updated it.
```

### Debrief

```text
Make me summarize this experiment in one sentence: the metric that moved, the
mechanism, and when the rule would fail. Correct any hand-waving.
```

### Capstone

```text
Mystery query <n>. My diagnosis is <...>, supported by <plan lines>. Do not
give me the fix. Challenge my bottleneck category and ask for the one change I
would test first.
```

---

## 10. Completion checklist

- [ ] M0–M1: can explain page cost vs column-chunk cost.
- [ ] M2: can read a plan and spot an estimate lie.
- [ ] M3: can predict index use, blockers, covering/visibility-map behavior.
- [ ] M4: can apply leftmost-prefix and index-order rules.
- [ ] M5: can explain partition vs zone-map vs cluster-prefix pruning.
- [ ] M6: can argue partition granularity tradeoffs in PG and Parquet.
- [ ] M7: can choose join strategy, check grain, and connect estimates to plans.
- [ ] M8: can identify build side, spilling, and skew’s limits in DuckDB.
- [ ] M9: can predict aggregate spill and judge rollups/pre-aggregation.
- [ ] M10: can diagnose four cold queries and falsify the heuristics.

If you can do those with plan evidence and one-change before/after metrics, you
have completed the lab — not just run the files.
