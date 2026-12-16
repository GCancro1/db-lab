-- ================================================================
-- M1 · E1.1 — Aggregate scan, row store (Postgres)
-- ================================================================
-- Question : How does Postgres charge for a filtered aggregate over 6M rows?
-- Predict  : run this BEFORE sql/colstore/m1_e1_aggregate_scan.sql.
--            - Which columns must be read?
--            - Roughly how many 8 KB pages / buffers?
--            - What scan node?
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> scan node, actual rows,
--            Rows Removed by Filter, Buffers: shared hit/read, Execution Time.
--            Compare with DuckDB's "Data Read" and "Total Time".
-- Lesson   : Row store reads heap pages (whole rows) to filter on l_shipdate
--            and project l_extendedprice/l_discount; the page count reflects
--            the row width, not just the columns selected.
-- Run      : make psql-file FILE=sql/rowstore/m1_e1_aggregate_scan.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
WHERE l_shipdate >= DATE '1995-01-01'
  AND l_shipdate <  DATE '1995-04-01';
