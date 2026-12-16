-- ================================================================
-- M5 · E5.1 — Column pruning: bytes read per column
-- ================================================================
-- Question : How does the Parquet column layout determine bytes read, and
--            which columns are physically large?
-- Predict  : before running:
--            - Which columns of lineitem are biggest on disk?
--            - Which column-heavy query reads more: SELECT * or 2 columns?
--            - Do row groups scanned change? Should they? Why not?
-- Metric   : EXPLAIN ANALYZE -> Data Read, Row Groups Scanned, scan
--            projections; parquet_metadata() compressed sizes per column.
-- Lesson   : Every Parquet column chunk is stored contiguously per row group.
--            DuckDB reads only projected columns; wide text columns
--            (l_comment) dominate bytes even if they are rarely needed.
--            Column pruning reduces bytes per row group, not row groups.
-- Run      : make duck-file FILE=sql/colstore/m5_e1_column_pruning.sql
-- ================================================================

SELECT '=== 1) Parquet column sizes (compressed / uncompressed MB) ===' AS step;
SELECT path_in_schema,
       round(sum(total_compressed_size) / 1e6, 2) AS compressed_mb,
       round(sum(total_uncompressed_size) / 1e6, 2) AS uncompressed_mb
FROM lineitem_parquet_meta
GROUP BY path_in_schema
ORDER BY sum(total_compressed_size) DESC;

SELECT '=== 2) SELECT * : reads every column' AS step;
EXPLAIN ANALYZE
SELECT * FROM lineitem_parquet;

SELECT '=== 3) Three narrow columns: same rows, far fewer bytes' AS step;
EXPLAIN ANALYZE
SELECT l_orderkey, l_shipdate, l_extendedprice
FROM lineitem_parquet;

SELECT '=== 4) Wide comment column is the expensive one' AS step;
EXPLAIN ANALYZE
SELECT l_comment FROM lineitem_parquet;
