-- ================================================================
-- M9 · E9.4 — Aggregate before joining: does it shrink the join enough?
-- ================================================================
-- Question : Is it faster to join lineitem to part and then GROUP BY brand,
--            or to aggregate lineitem to per-part revenue first (200k rows)
--            and join that to part?
-- Predict  : - Query 1: join 6M lineitem rows to 200k part rows on partkey,
--              then HashAggregate to 25 brands.
--            - Query 2: MATERIALIZED CTE pre-aggregates lineitem to 200k
--              (partkey, revenue) rows, then joins part and aggregates to
--              25 brands. It shrinks the join input ~30x (6M -> 200k), BUT
--              it adds a high-cardinality GROUP BY (200k groups) + a
--              materialization/sort over lineitem; measure whether it wins.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> join input rows, Aggregate nodes,
--            Memory/Disk/Batches, Buffers, Execution Time.
-- Lesson   : "Pre-aggregate before joining" only helps when the aggregation
--            actually shrinks the join input cheaply and the join is the
--            dominant cost. Here the join is already a cheap hash join on
--            unique part keys, while grouping 6M rows to 200k keys is itself
--            expensive -> pre-aggregation can be slower. Measure; don't assume.
--            (Compare DuckDB E9.4: same lesson, different numbers.)
-- Run      : make psql-file FILE=sql/rowstore/m9_e4_agg_before_join.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Join first, then aggregate to brand (25 groups)
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.p_brand, sum(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM lineitem l
JOIN part p ON l.l_partkey = p.p_partkey
GROUP BY p.p_brand
ORDER BY revenue DESC;

\echo === 2) Pre-aggregate to partkey (200k groups), then join to part
EXPLAIN (ANALYZE, BUFFERS)
WITH li AS MATERIALIZED (
  SELECT l.l_partkey,
         sum(l.l_extendedprice * (1 - l.l_discount)) AS revenue
  FROM lineitem l
  GROUP BY l.l_partkey
)
SELECT p.p_brand, sum(li.revenue) AS revenue
FROM li
JOIN part p ON li.l_partkey = p.p_partkey
GROUP BY p.p_brand
ORDER BY revenue DESC;
