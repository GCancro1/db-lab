-- ================================================================
-- M10 · Mystery query — Postgres #1
-- ================================================================
-- Diagnose with the checklist in sql/capstone/README.md.
-- Do not read SOLUTIONS.md until you have written your diagnosis!
--
-- Run: make psql-file FILE=sql/capstone/mystery_pg_1.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

EXPLAIN (ANALYZE, BUFFERS)
SELECT o.o_orderkey, o.o_orderdate, o.o_totalprice
FROM customer c
JOIN orders o ON o.o_custkey = c.c_custkey
WHERE c.c_custkey = 3451
ORDER BY o.o_orderdate;
