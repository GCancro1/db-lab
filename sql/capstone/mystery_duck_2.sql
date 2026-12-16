-- ================================================================
-- M10 · Mystery query — DuckDB #2
-- ================================================================
-- Diagnose with the checklist in sql/capstone/README.md.
-- Do not read SOLUTIONS.md until you have written your diagnosis!
--
-- Run: make duck-file FILE=sql/capstone/mystery_duck_2.sql
-- ================================================================

EXPLAIN ANALYZE
SELECT sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_sorted
WHERE strftime(l_shipdate, '%Y-%m') = '1995-03';
