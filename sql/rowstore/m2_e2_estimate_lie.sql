-- ================================================================
-- M2 · E2.2 — Find the lie: estimated vs actual rows
-- ================================================================
-- Question : When the estimate is wrong, how far off is it, and does ANALYZE
--            fix it?
-- Predict  : look at the Seq Scan's `rows=` vs `actual ... rows=` on query 1.
--            - Is it off by 10x? 100x?
--            - Does the expression `extract(year FROM date)` let Postgres use
--              column statistics / an index on l_shipdate?
-- Metric   : estimated rows vs actual rows, Buffers, Execution Time.
-- Observe  : 1) function-wrapped predicate -> planner assumes a generic
--               selectivity, actual ~15% of the table.
--            2) rewrite to a half-open date range -> estimate is accurate.
--            3) ANALYZE + re-run function query -> estimate is STILL wrong:
--               the problem is the expression, not stale statistics.
--            4) correlated columns: l_returnflag/l_linestatus are correlated
--               (valid pairs are A/F, N/F, N/O, R/F -- R/F has ~1.48M rows).
--               Default independence assumption (0.25 * 0.5) underestimates.
--               CREATE STATISTICS (dependencies) helps the estimate.
-- Lesson   : Row estimates drive join strategy and memory. Non-sargable
--            expressions (function/cast on a column) both hide statistics and
--            block indexes. Rewriting as a range predicate fixes both.
--            For correlated columns, extended statistics describe the
--            correlation that per-column stats miss.
-- Run      : make psql-file FILE=sql/rowstore/m2_e2_estimate_lie.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Function on column: compare est rows vs actual rows
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE extract(year FROM l_shipdate) = 1995;

\echo === 2) Rewrite as a sargable range
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE l_shipdate >= DATE '1995-01-01'
  AND l_shipdate <  DATE '1996-01-01';

\echo === 3) ANALYZE, then run the function query again
ANALYZE lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE extract(year FROM l_shipdate) = 1995;

\echo === 4) Correlated predicates: estimate before extended stats
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE l_returnflag = 'R' AND l_linestatus = 'F';

\echo === 5) Add extended statistics, ANALYZE, re-check estimate
CREATE STATISTICS IF NOT EXISTS stat_li_flags (dependencies)
  ON l_returnflag, l_linestatus FROM lineitem;
ANALYZE lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE l_returnflag = 'R' AND l_linestatus = 'F';

-- restore baseline catalog state
DROP STATISTICS IF EXISTS stat_li_flags;
ANALYZE lineitem;
