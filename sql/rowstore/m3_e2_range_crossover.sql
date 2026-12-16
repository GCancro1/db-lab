-- ================================================================
-- M3 · E3.2 — Range selectivity crossover
-- ================================================================
-- Question : How selective must a date range be before Postgres prefers an
--            index over a sequential scan?
-- Predict  : before running, for a B-tree index on l_shipdate:
--            - 1 day  (~3k rows, 0.05%): likely Index/Bitmap Heap Scan
--            - 1 month (~78k rows, 1.3%): Bitmap Heap Scan (still random I/O)
--            - 1 quarter (~225k, 3.8%): Bitmap Heap Scan or Seq Scan?
--            - 1 year (~915k, 15%): likely Seq Scan
--            - all rows: Seq Scan
--            Watch Buffers: random heap page fetches vs ~115k pages for a
--            sequential scan. Also note count(*) can use an Index Only Scan
--            (index is smaller than heap); we SUM a non-indexed column so the
--            comparison is honest.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> scan node, Buffers shared read/hit,
--            rows, Execution Time.
-- Lesson   : Index cost grows with matched rows + random page fetches; past a
--            few percent of the table a sequential scan is cheaper. The
--            crossover is a planner cost decision, not a fixed %
--            (also depends on correlation/clustering).
-- Run      : make psql-file FILE=sql/rowstore/m3_e2_range_crossover.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_lineitem_shipdate;
CREATE INDEX idx_lineitem_shipdate ON lineitem(l_shipdate);
ANALYZE lineitem;

\echo === 1 seed row: one day (1995-03-01 .. 1995-03-02)
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-03-02';

\echo === 2) one month (March 1995)
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

\echo === 3) one quarter (Q1 1995)
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-01-01' AND l_shipdate < DATE '1995-04-01';

\echo === 4) one year (1995)
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-01-01' AND l_shipdate < DATE '1996-01-01';

\echo === 5) full table
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem;

DROP INDEX IF EXISTS idx_lineitem_shipdate;
