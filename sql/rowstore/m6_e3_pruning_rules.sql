-- ================================================================
-- M6 · E6.3 — Pruning rules & parameter behavior
-- ================================================================
-- Question : Which predicates let Postgres prune partitions? What happens
--            with a prepared statement using parameters?
-- Predict  : - `o_orderdate >= ... AND o_orderdate < ...` on constants ->
--              one partition in the plan.
--            - `date_trunc('month', o_orderdate) = DATE '1995-03-01'` wraps
--              the partition key in a function -> no constant range match ->
--              ALL 84 partitions scanned.
--            - Generic prepared plan (`plan_cache_mode = force_generic_plan`):
--              pruning cannot happen at plan time for unknown $1/$2, but
--              Postgres can prune at execution time -> watch for
--              `Subplans Removed: 83`.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> partitions present in plan,
--            Subplans Removed, buffers, planning vs execution time.
-- Lesson   : Partition pruning works on Boolean range/equality constraints
--            the planner can derive directly on the partition key. Functions
--            or casts on the key break plan-time pruning. Parameters can
--            still be pruned at execution time for Append plans.
-- Run      : make psql-file FILE=sql/rowstore/m6_e3_pruning_rules.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP TABLE IF EXISTS orders_part_month CASCADE;
CREATE TABLE orders_part_month (LIKE orders INCLUDING DEFAULTS)
  PARTITION BY RANGE (o_orderdate);

DO $$
DECLARE d date := DATE '1992-01-01';
BEGIN
  WHILE d < DATE '1999-01-01' LOOP
    EXECUTE format(
      'CREATE TABLE orders_part_month_%s PARTITION OF orders_part_month
         FOR VALUES FROM (%L) TO (%L)',
      to_char(d, 'YYYY_MM'), d, (d + INTERVAL '1 month')::date);
    d := (d + INTERVAL '1 month')::date;
  END LOOP;
END $$;
INSERT INTO orders_part_month SELECT * FROM orders;
ANALYZE orders_part_month;

\echo === 1) Sargable range on partition key (constants): one partition
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders_part_month
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 2) Function on partition key: all 84 partitions appear (long output)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*)
FROM orders_part_month
WHERE date_trunc('month', o_orderdate) = DATE '1995-03-01';

\echo === 3) Rewrite function as range: pruning returns
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders_part_month
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 4) Prepared statement, generic plan: runtime pruning
PREPARE q_month(date, date) AS
  SELECT count(*)
  FROM orders_part_month
  WHERE o_orderdate >= $1 AND o_orderdate < $2;

SET plan_cache_mode = force_generic_plan;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
EXECUTE q_month(DATE '1995-03-01', DATE '1995-04-01');

RESET plan_cache_mode;
DEALLOCATE q_month;
DROP TABLE orders_part_month CASCADE;
