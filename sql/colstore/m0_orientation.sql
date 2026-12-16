-- ================================================================
-- M0 — Orientation (DuckDB / column store + Parquet)
-- ================================================================
-- Question : What does a DuckDB plan tell me, and where is bytes/time read?
-- Predict  : before running:
--            - Which fields replace Postgres' Buffers?
--            - What does count(*) cost in a column store with Parquet stats?
-- Metric   : EXPLAIN ANALYZE summary (Total Time, Data Read/Data Written),
--            Table Scan (Row Groups Scanned, Total Files Read, Filters,
--            projections), operator rows and per-operator time.
-- Observe  : 1) filtered SUM on TPC-H lineitem table
--            2) a simple COUNT(*) (metadata / stats instead of reading rows)
--            3) column sizes / row groups in the Parquet variant
-- Lesson   : Column store cost ≈ columns touched × row groups/files touched.
--            DuckDB reports bytes read rather than pages. Parquet metadata
--            (row-group min/max, null counts) can answer some queries with
--            almost no data read.
-- Run      : make duck-file FILE=sql/colstore/m0_orientation.sql
-- ================================================================

SELECT '=== 1) Filtered aggregate on DuckDB lineitem table' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem
WHERE l_shipdate >= DATE '1995-01-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 2) COUNT(*) reads metadata, not rows' AS step;
EXPLAIN ANALYZE
SELECT count(*) FROM lineitem;

SELECT '=== 3) Parquet file metadata: row groups and columns' AS step;
SELECT count(DISTINCT row_group_id) AS row_groups,
       count(DISTINCT path_in_schema) AS columns
FROM lineitem_parquet_meta;
