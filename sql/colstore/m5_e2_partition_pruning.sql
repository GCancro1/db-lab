-- ================================================================
-- M5 · E5.2 — Partition pruning on Hive-partitioned lineitem_hive
-- ================================================================
-- Question : Which predicates let DuckDB skip files in the partitioned
--            dataset lineitem_hive (one directory per ship_year/ship_month)?
-- Predict  : - ship_year = 1995 AND ship_month = 3 -> file filter chooses 1/84
--              files (direct partition-column equality).
--            - ship_year BETWEEN 1995 AND 1996 -> 24/84 files.
--            - l_shipdate range for March 1995 -> partition predicate is not
--              on ship_year/ship_month, but each file's row-group stats can
--              prune row groups; watch Total Files Read vs Row Groups Scanned.
--            - l_returnflag = 'R' (not a partition key) -> scans all 84 files.
--            - strftime(l_shipdate, '%Y-%m') = '1995-03' (function wraps the
--              date column) -> cannot prune files/row groups -> scans all.
-- Metric   : EXPLAIN ANALYZE -> Scanning Files, File Filters, Total Files
--            Read, Row Groups Scanned, Data Read, Total Time.
-- Lesson   : Partition pruning compares partition columns directly to
--            constants/ranges. Wrapping the predicate in a function hides the
--            relationship from metadata. Partition-column filters skip whole
--            files cheaply; non-partition filters fall back to row-group
--            stats/full scans.
-- Run      : make duck-file FILE=sql/colstore/m5_e2_partition_pruning.sql
-- ================================================================

SELECT '=== 0) Dataset shape: 84 monthly files' AS step;
SELECT count(*) AS hive_files FROM lineitem_hive_files;

SELECT '=== 1) Direct partition columns: one month (1/84 files) ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE ship_year = 1995 AND ship_month = 3;

SELECT '=== 2) Partition column range: two years (24/84 files) ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE ship_year >= 1995 AND ship_year <= 1996;

SELECT '=== 3) Range on date column (row-group stats, not partition filter) ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 4) Non-partition predicate (l_returnflag): all files touched ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_hive
WHERE l_returnflag = 'R';

SELECT '=== 5) Function-wrapped date predicate: no pruning (all 84 files) ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE strftime(l_shipdate, '%Y-%m') = '1995-03';

SELECT '=== 6) Control: direct partition predicate again (compare Data Read) ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_hive
WHERE ship_year = 1995 AND ship_month = 3;
