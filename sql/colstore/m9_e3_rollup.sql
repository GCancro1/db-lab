-- ================================================================
-- M9 · E9.3 — Materialization tradeoff in DuckDB: monthly rollup
-- ================================================================
-- Question : Is a pre-aggregated monthly rollup worth it when the column
--            store can scan 2-3 columns cheaply? What can't it answer?
-- Predict  : - Base query 1997 monthly totals reads l_shipdate,
--              l_returnflag, l_extendedprice, l_discount (a few columns) and
--              scans all 6M rows; still much cheaper than PG's heap scan.
--            - Rollup table has ~100 rows, so rollup query takes almost no
--              time/bytes.
--            - Compare build cost (one full scan + group) against repeated
--              scans; rollup cannot answer per-customer breakdown without
--              going back to base tables.
-- Metric   : `.timer on` for CTAS build; EXPLAIN ANALYZE -> Data Read, rows,
--            Row Groups Scanned, Total Time for base vs rollup; row count of
--            rollup.
-- Lesson   : Pre-aggregation can still help recurring dashboards, but in a
--            column store the avoided scan may be small enough that a rollup
--            isn't worth freshness/maintenance complexity. Measure the scan
--            actually avoided over expected query count.
-- Run      : make duck-file FILE=sql/colstore/m9_e3_rollup.sql
-- ================================================================

.timer on
DROP TABLE IF EXISTS monthly_sales;
CREATE TEMP TABLE monthly_sales AS
SELECT date_trunc('month', l_shipdate)::DATE AS month,
       l_returnflag,
       count(*) AS line_count,
       sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
GROUP BY 1, 2;

.timer off

SELECT '=== Rollup table size ===' AS step;
SELECT count(*) AS rollup_rows FROM monthly_sales;

SELECT '=== 1) Base query: 1997 monthly totals from 6M rows ===' AS step;
EXPLAIN ANALYZE
SELECT date_trunc('month', l_shipdate)::DATE AS month,
       l_returnflag,
       sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
WHERE l_shipdate >= DATE '1997-01-01' AND l_shipdate < DATE '1998-01-01'
GROUP BY 1, 2
ORDER BY 1, 2;

SELECT '=== 2) Rollup query: same answer from ~100 rows ===' AS step;
EXPLAIN ANALYZE
SELECT month, l_returnflag, revenue
FROM monthly_sales
WHERE month >= DATE '1997-01-01' AND month < DATE '1998-01-01'
ORDER BY 1, 2;

SELECT '=== 3) What the rollup cannot answer: per-customer breakdown ===' AS step;
EXPLAIN ANALYZE
SELECT o.o_custkey, sum(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM lineitem l
JOIN orders o ON o.o_orderkey = l.l_orderkey
WHERE l.l_shipdate >= DATE '1997-01-01' AND l.l_shipdate < DATE '1998-01-01'
GROUP BY o.o_custkey
LIMIT 10;
