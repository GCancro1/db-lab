-- ================================================================
-- M0 — Orientation (Postgres / row store)
-- ================================================================
-- Question : What does a plan tell me, and where is cost reported?
-- Predict  : before running, write in notebook/RESULTS.md:
--            - Which query will touch more buffers? By roughly how much?
--            - What scan node do you expect for each?
-- Metric   : EXPLAIN (ANALYZE, BUFFERS):
--              node type, estimated vs actual rows, loops,
--              Buffers: shared hit / read, I/O Timings (read syscalls),
--              Rows Removed by Filter, Planning Time / Execution Time
-- Runtime  : Execution Time = operator CPU + buffer access + I/O syscalls
--            (I/O Timings) + JIT + parallel coordination. Planning Time is
--            separate. Buffers hit/read = shared_buffers residency only;
--            `read` is NOT a physical-disk count (OS page cache may serve it).
-- Observe  : 1) count all of lineitem  -> big sequential scan
--            2) point lookup on orders -> PK index scan, a handful of pages
--            3) table vs index sizes (why an index-only scan can be cheap)
-- Lesson   : "Cost" in Postgres is page reads + CPU estimates. Buffers shows
--            actual pages touched. Always read the plan for WHERE work goes,
--            not just wall-clock time.
-- Run      : make psql-file FILE=sql/rowstore/m0_orientation.sql
-- ================================================================

\timing on
SET track_io_timing = on;

\echo === 1) Full-table aggregate
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM lineitem;

\echo === 2) Single-row lookup
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE o_orderkey = 123456;

\echo === 3) Heap vs index sizes
SELECT relname,
       pg_size_pretty(pg_relation_size(oid)) AS heap_size,
       pg_size_pretty(pg_indexes_size(oid))  AS index_size
FROM pg_class
WHERE relname IN ('region', 'nation', 'customer', 'orders', 'lineitem')
  AND relkind = 'r'
ORDER BY pg_total_relation_size(oid) DESC;
