-- ================================================================
-- M5 · E5.3 — Zone maps / row-group min/max and clustering
-- ================================================================
-- Question : Can a narrow date filter skip row groups without an index? What
--            makes row-group min/max statistics useful?
-- Predict  : - Unsorted lineitem.parquet: each row group contains rows from
--              the whole 1992-1998 date range, so every row group's
--              l_shipdate min/max overlaps March 1995 -> 49/49 scanned.
--            - lineitem_sorted_shipdate: rows clustered by l_shipdate; row
--              groups cover narrow, mostly non-overlapping ranges -> only
--              1/49 row groups scanned for March 1995.
--            Same SQL, no index; only layout changed.
-- Metric   : parquet_metadata() -> stats_min_value / stats_max_value per
--            row group; EXPLAIN ANALYZE -> Row Groups Scanned, Data Read,
--            Total Time.
-- Lesson   : Parquet stores per-row-group min/max zone maps. Pruning works
--            only if predicates can be compared to those stats and if data
--            is clustered so ranges don't overlap. Row-group min/max is
--            block-level pruning (no random seeks), not a B-tree.
-- Run      : make duck-file FILE=sql/colstore/m5_e3_zone_maps.sql
-- ================================================================

SELECT '=== 1) Zone maps: sorted file (narrow per-row-group date ranges) ===' AS step;
SELECT CAST(row_group_id AS INT) AS rg,
       stats_min_value AS min_shipdate,
       stats_max_value AS max_shipdate
FROM lineitem_sorted_meta
WHERE path_in_schema = 'l_shipdate'
ORDER BY CAST(row_group_id AS INT)
LIMIT 6;

SELECT '=== 2) Zone maps: unsorted file (every row group spans years) ===' AS step;
SELECT CAST(row_group_id AS INT) AS rg,
       stats_min_value AS min_shipdate,
       stats_max_value AS max_shipdate
FROM lineitem_parquet_meta
WHERE path_in_schema = 'l_shipdate'
ORDER BY CAST(row_group_id AS INT)
LIMIT 6;

SELECT '=== 3) Unsorted file: March 1995 scans all 49 row groups ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_parquet
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 4) Sorted file: same query skips to 1 row group ===' AS step;
EXPLAIN ANALYZE
SELECT SUM(l_extendedprice * (1 - l_discount)) AS revenue
FROM lineitem_sorted
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';
