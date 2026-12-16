-- ================================================================
-- M10 · Mystery query — DuckDB #1
-- ================================================================
-- Diagnose with the checklist in sql/capstone/README.md.
-- Do not read SOLUTIONS.md until you have written your diagnosis!
--
-- Run: make duck-file FILE=sql/capstone/mystery_duck_1.sql
-- ================================================================

EXPLAIN ANALYZE
SELECT ship_year, ship_month,
       sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE strftime(l_shipdate, '%Y-%m') = '1995-03'
GROUP BY 1, 2
ORDER BY 1, 2;
