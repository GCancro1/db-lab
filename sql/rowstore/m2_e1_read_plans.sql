-- ================================================================
-- M2 · E2.1 — Read five Postgres plans fluently
-- ================================================================
-- Question : Which node does the most work in each plan, and why?
-- Predict  : before running, write for each query:
--            - scan node (Seq / Index / Bitmap Heap / Index Only)
--            - join type if any (Nested Loop / Hash / Merge)
--            - rough Buffer count
-- Metric   : EXPLAIN (ANALYZE, BUFFERS). For every node learn to say:
--              node type, cost range, est vs actual rows, loops,
--              self time, Buffers hit/read, Rows Removed by Filter.
-- Lesson   : - Buffers are the physical IO pages actually touched.
--            - actual time is cumulative from node start; multiply by loops.
--            - est rows vs actual rows tells you whether the optimizer knew
--              what it was doing.
-- Run      : make psql-file FILE=sql/rowstore/m2_e1_read_plans.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Point lookup on the PK: Index Scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE o_orderkey = 123456;

\echo === 2) Range filter on an unindexed column: Seq Scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem
WHERE l_shipdate >= DATE '1997-01-01'
  AND l_shipdate <  DATE '1997-01-08';

\echo === 3) Filter + GROUP BY + ORDER BY
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderpriority, count(*) AS orders
FROM orders
WHERE o_orderdate >= DATE '1997-01-01'
  AND o_orderdate <  DATE '1997-02-01'
GROUP BY o_orderpriority
ORDER BY orders DESC;

\echo === 4) Join + filter + GROUP BY
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.c_mktsegment, count(*) AS orders
FROM orders o
JOIN customer c ON c.c_custkey = o.o_custkey
WHERE o.o_orderdate >= DATE '1998-01-01'
GROUP BY c.c_mktsegment
ORDER BY c.c_mktsegment;

\echo === 5) PK lookup on a composite key (leading column)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM lineitem
WHERE l_orderkey = 123456
ORDER BY l_linenumber;
