-- ================================================================
-- M7 · E7.4 — Grain & fan-out: know your join's cardinality
-- ================================================================
-- Question : What happens to row counts and aggregates when a join is not at
--            the intended grain? How do semi-joins avoid duplication?
-- Predict  : - lineitem has ~6.0M rows. partsupp has 4 rows per part (one per
--              supplier), 800k rows. Joining lineitem to partsupp on partkey
--              ONLY multiplies every lineitem row by 4 (each lineitem's part
--              matches 4 partsupp rows) -> ~24.0M rows and ~4x revenue.
--            - Joining on the full key (l_partkey, l_suppkey) is 1:1 at
--              lineitem grain -> 6,001,215 rows and the true revenue.
--            - EXISTS (semi-join) returns each part at most once (200k rows);
--              JOIN + COUNT(DISTINCT) also deduplicates but pays an extra
--              aggregate/sort over 6M joined rows.
-- Metric   : actual rows, count, SUM values, plan node/join type, Buffers,
--            Execution Time.
-- Lesson   : Always check the join key's uniqueness (grain). Fan-out silently
--            multiplies rows and corrupts SUM/COUNT; semi-joins express
--            "exists" without duplication. COUNT(DISTINCT) can mask fan-out
--            but doesn't fix the wasted work or SUM distortion.
-- Run      : make psql-file FILE=sql/rowstore/m7_e4_grain_fanout.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === Baseline: true lineitem row count and revenue
SELECT count(*) AS line_rows,
       round(SUM(l_extendedprice * (1 - l_discount)), 2) AS true_revenue
FROM lineitem;

\echo === 1) WRONG grain: join on partkey only -> 4x fan-out
SELECT count(*) AS joined_rows,
       round(SUM(l_extendedprice * (1 - l_discount)), 2) AS distorted_revenue
FROM lineitem l
JOIN partsupp ps ON l.l_partkey = ps.ps_partkey;

\echo === 1 plan) Why: Hash Join on partkey only, 6M x 800k -> ~24M
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem l
JOIN partsupp ps ON l.l_partkey = ps.ps_partkey;

\echo === 2) Correct grain: join on (partkey, suppkey) -> 6M rows
SELECT count(*) AS joined_rows,
       round(SUM(l.l_extendedprice * (1 - l.l_discount)), 2) AS true_revenue
FROM lineitem l
JOIN partsupp ps
  ON l.l_partkey = ps.ps_partkey
 AND l.l_suppkey = ps.ps_suppkey;

\echo === 3) Semi-join EXISTS: each part at most once (200k rows)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM part p
WHERE EXISTS (
  SELECT 1 FROM lineitem l WHERE l.l_partkey = p.p_partkey
);

\echo === 4) JOIN + COUNT(DISTINCT): dedupes 6M joined rows after the fact
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(DISTINCT p.p_partkey)
FROM part p
JOIN lineitem l ON l.l_partkey = p.p_partkey;
