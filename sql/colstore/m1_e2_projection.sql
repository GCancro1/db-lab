-- ================================================================
-- M1 · E1.2 — Projection: SELECT * vs a few columns (DuckDB / Parquet)
-- ================================================================
-- Question : Does selecting fewer columns reduce bytes read in a column store?
-- Predict  : run after sql/rowstore/m1_e2_projection.sql. Predict:
--            - SELECT * reads all 16 columns -> Data Read ~200+ MB.
--            - Selecting 3 columns reads only those column chunks ->
--              Data Read should drop by several times.
--            - Both still scan all 49 row groups (all 6M rows) because no
--              predicate prunes them; projection is orthogonal to row-group
--              pruning.
-- Metric   : EXPLAIN ANALYZE -> Data Read, Row Groups Scanned, projections
--            listed in Table Scan, Total Time.
-- Lesson   : Column pruning is the column store's superpower: bytes read scale
--            with columns needed, not row width. A row store still reads the
--            same heap pages for 3 columns or SELECT * (see rowstore E1.2).
-- Run      : make duck-file FILE=sql/colstore/m1_e2_projection.sql
-- ================================================================

SELECT '=== 1) SELECT * : all columns' AS step;
EXPLAIN ANALYZE
SELECT * FROM lineitem_parquet;

SELECT '=== 2) Three columns' AS step;
EXPLAIN ANALYZE
SELECT l_orderkey, l_shipdate, l_extendedprice
FROM lineitem_parquet;

SELECT '=== 3) Two columns' AS step;
EXPLAIN ANALYZE
SELECT l_extendedprice, l_discount
FROM lineitem_parquet;
