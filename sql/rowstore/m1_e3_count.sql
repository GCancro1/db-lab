-- ================================================================
-- M1 · E1.3 — COUNT(*) vs COUNT(col) vs SUM(col) (Postgres)
-- ================================================================
-- Question : Does telling Postgres you only need one column change the work?
-- Predict  : will Buffers differ among:
--            - count(*)
--            - count(l_comment)
--            - sum(l_extendedprice)
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> scan node, rows, Buffers.
-- Lesson   : In a row store, all three read heap pages/rows; the difference is
--            only expression evaluation, not columns skipped. Contrast with
--            DuckDB's column-store behavior (sql/colstore/m1_e3_count.sql):
--            count(*) is answered from metadata, sum(col) reads ~one column.
-- Run      : make psql-file FILE=sql/rowstore/m1_e3_count.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === count(*)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM lineitem;

\echo === count(l_comment)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(l_comment) FROM lineitem;

\echo === sum(l_extendedprice)
EXPLAIN (ANALYZE, BUFFERS)
SELECT sum(l_extendedprice) FROM lineitem;
