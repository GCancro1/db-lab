-- ================================================================
-- M9 · E9.2 — COUNT(DISTINCT ...) in Postgres (exact only)
-- ================================================================
-- Question : How does an exact COUNT(DISTINCT) get executed, and how does its
--            cost depend on the number of distinct values?
-- Predict  : - l_partkey has 200k distinct values; l_orderkey has 1.5M.
--              Postgres has no built-in approximate count, so both are exact:
--              it must keep/dedup every distinct value (HashAggregate or
--              Sort + Unique), which costs memory/sort proportional to the
--              number of distinct keys.
--            - COUNT(DISTINCT l_orderkey) should be more expensive / spill
--              more than l_partkey.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Aggregate node (HashAggregate vs
--            GroupAggregate/Sort), Memory/Disk/Batches, Buffers, time.
-- Lesson   : Exact distinct count is a grouping/sort problem; cardinality of
--            the expression drives cost. (DuckDB has approx_count_distinct;
--            see sql/colstore/m9_e2_count_distinct.sql for the approximate
--            tradeoff and speed.)
-- Run      : make psql-file FILE=sql/rowstore/m9_e2_count_distinct.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) COUNT(DISTINCT l_partkey): 200k distinct values
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(DISTINCT l_partkey) FROM lineitem;

\echo === 2) COUNT(DISTINCT l_orderkey): 1.5M distinct values
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(DISTINCT l_orderkey) FROM lineitem;
