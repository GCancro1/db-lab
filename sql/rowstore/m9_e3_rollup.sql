-- ================================================================
-- M9 · E9.3 — Materialization tradeoff: monthly rollup table
-- ================================================================
-- Question : How much cheaper is querying a pre-aggregated monthly rollup than
--            scanning 6M lineitem rows — and what does it cost / lose?
-- Predict  : - Building monthly_sales scans all 6M lineitem rows once.
--            - Querying 1997 monthly totals from lineitem scans/filters ~6M
--              rows (base cost each time); querying monthly_sales touches
--              ~24 rows -> orders of magnitude fewer buffers/time.
--            - The rollup cannot answer a per-customer breakdown; that query
--              still pays the full base-table scan.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Buffers, rows, Execution Time;
--            rollup build time vs rollup query time; row count of rollup.
-- Lesson   : Pre-aggregation trades freshness, flexibility, and maintenance
--            (rebuild cost/rules) for a huge scan reduction for recurring
--            fixed-grain queries. Only worth it if the avoided scan is actually
--            expensive relative to write/refresh cost. In column stores,
--            scanning 2-3 columns can already be cheap (see DuckDB E9.3).
-- Run      : make psql-file FILE=sql/rowstore/m9_e3_rollup.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP TABLE IF EXISTS monthly_sales;
CREATE TEMP TABLE monthly_sales AS
SELECT date_trunc('month', l_shipdate)::date AS month,
       l_returnflag,
       count(*) AS line_count,
       sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
GROUP BY 1, 2;

ANALYZE monthly_sales;

\echo === Rollup table size: ~100 rows
SELECT count(*) AS rollup_rows FROM monthly_sales;

\echo === 1) Base query: compute 1997 monthly totals from 6M rows
EXPLAIN (ANALYZE, BUFFERS)
SELECT date_trunc('month', l_shipdate)::date AS month,
       l_returnflag,
       sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
WHERE l_shipdate >= DATE '1997-01-01' AND l_shipdate < DATE '1998-01-01'
GROUP BY 1, 2
ORDER BY 1, 2;

\echo === 2) Rollup query: same answer from ~100 rows
EXPLAIN (ANALYZE, BUFFERS)
SELECT month, l_returnflag, revenue
FROM monthly_sales
WHERE month >= DATE '1997-01-01' AND month < DATE '1998-01-01'
ORDER BY 1, 2;

\echo === 3) What the rollup cannot answer: per-customer breakdown
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.o_custkey, sum(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM lineitem l
JOIN orders o ON o.o_orderkey = l.l_orderkey
WHERE l.l_shipdate >= DATE '1997-01-01' AND l.l_shipdate < DATE '1998-01-01'
GROUP BY o.o_custkey
LIMIT 10;

DROP TABLE monthly_sales;
