-- ================================================================
-- M6 · E6.4 — Parquet file granularity: many small files vs one big file
-- ================================================================
-- Question : What is the column-store version of the partitioning tradeoff?
--            lineitem_hive is 84 monthly files; lineitem.parquet is one file.
-- Predict  : - Selective query for one month on lineitem_hive -> partition
--              pruning picks 1/84 files, Data Read tiny (~0.5MB).
--            - Same month on the single unsorted lineitem.parquet -> scans
--              all 49 row groups and reads ~44MB.
--            - Full-dataset sum: one big file has no per-file overhead (1
--              file/49 row groups); 84 small files pay metadata/listing
--              overhead for 84 files, though total bytes read are similar.
-- Metric   : EXPLAIN ANALYZE -> Scanning Files / Total Files Read, Row Groups
--            Scanned, Data Read, Total Time.
-- Lesson   : Many small partitions/files help pruning for selective queries
--            but add metadata/file overhead and can hurt broad scans; one big
--            file is efficient for full scans but cannot skip by partition.
--            Granularity is a tradeoff (monthly vs yearly vs daily = 2555
--            tiny files at SF=1).
-- Run      : make duck-file FILE=sql/colstore/m6_e4_parquet_pieces.sql
-- ================================================================

SELECT '=== 0) File counts ===' AS step;
SELECT (SELECT count(*) FROM lineitem_hive_files) AS hive_files;

SELECT '=== 1) One month on 84 monthly files: prunes to 1 file ===' AS step;
EXPLAIN ANALYZE
SELECT sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE ship_year = 1995 AND ship_month = 3;

SELECT '=== 2) One month on one unsorted file: scans all row groups ===' AS step;
EXPLAIN ANALYZE
SELECT sum(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_parquet
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 3) Full scan: one big file ===' AS step;
EXPLAIN ANALYZE
SELECT sum(l_extendedprice) FROM lineitem_parquet;

SELECT '=== 4) Full scan: 84 monthly files (metadata/file overhead) ===' AS step;
EXPLAIN ANALYZE
SELECT sum(l_extendedprice) FROM lineitem_hive;
