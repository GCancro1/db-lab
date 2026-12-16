-- ================================================================
-- M10 · Mystery query — Postgres #2
-- ================================================================
-- Diagnose with the checklist in sql/capstone/README.md.
-- Do not read SOLUTIONS.md until you have written your diagnosis!
--
-- Run: make psql-file FILE=sql/capstone/mystery_pg_2.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS line_rows,
       round(sum(l.l_extendedprice * (1 - l.l_discount)), 2) AS revenue
FROM lineitem l
JOIN partsupp ps ON l.l_partkey = ps.ps_partkey;
