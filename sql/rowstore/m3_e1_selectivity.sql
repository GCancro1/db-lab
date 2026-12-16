-- ================================================================
-- M3 · E3.1 — When does an index win? Point lookup vs unindexed filter
-- ================================================================
-- Question : What does an index buy for a selective lookup, and what does a
--            filter on an unindexed column cost instead?
-- Predict  : before running:
--            - Which queries use an index, which force a Seq Scan?
--            - Roughly how many buffers does each touch?
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> node type, Buffers shared hit/read,
--            Execution Time, rows. A 1-row lookup via B-tree should touch a
--            handful of 8 KB pages; a full scan of lineitem ~115k pages.
-- Lesson   : B-tree index = log(N) descent + random heap fetch; wins when the
--            predicate matches a tiny fraction of rows AND the column is
--            indexed. Without an index, EVERY predicate pays a full scan.
--            Note: lineitem's PK is (l_orderkey, l_linenumber), so filtering
--            on the leading column l_orderkey uses the PK; l_partkey does not.
-- Run      : make psql-file FILE=sql/rowstore/m3_e1_selectivity.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) orders PK lookup (indexed)
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE o_orderkey = 123456;

\echo === 2) orders by unindexed o_custkey (no index by design)
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE o_custkey = 123;

\echo === 3) lineitem by leading PK column l_orderkey (indexed)
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM lineitem WHERE l_orderkey = 123456;

\echo === 4) lineitem by unindexed l_partkey
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM lineitem WHERE l_partkey = 12345;
