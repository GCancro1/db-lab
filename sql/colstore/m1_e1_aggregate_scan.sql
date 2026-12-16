-- ================================================================
-- M1 · E1.1 — Aggregate scan, column store (DuckDB / Parquet)
-- ================================================================
-- Question : How does DuckDB charge for the same filtered aggregate over 6M
--            rows on Parquet compared with Postgres' heap page reads?
-- Predict  : run after sql/rowstore/m1_e1_aggregate_scan.sql. Predict:
--            - Which columns are read from the Parquet file?
--            - Data Read should be roughly the compressed size of those
--              columns (not the whole row/table), and every row group is
--              scanned because the file is not sorted/clustered by shipdate.
-- Metric   : EXPLAIN ANALYZE -> Total Time, Data Read, Row Groups Scanned,
--            rows in/out, filter placement. Compare Postgres Buffers/Execution
--            Time from the rowstore file (pages read of whole rows).
-- Lesson   : Column store reads only l_shipdate, l_extendedprice, l_discount
--            column chunks; row store reads whole heap pages containing every
--            column. Without clustering/zone maps a narrow filter still scans
--            all row groups (it just reads fewer columns).
-- Run      : make duck-file FILE=sql/colstore/m1_e1_aggregate_scan.sql
-- ================================================================

SELECT '=== E1.1: filtered aggregate over Parquet lineitem' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_parquet
WHERE l_shipdate >= DATE '1995-01-01'
  AND l_shipdate <  DATE '1995-04-01';
