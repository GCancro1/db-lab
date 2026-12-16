-- ================================================================
-- M1 · E1.3 — COUNT(*) vs COUNT(col) vs SUM(col) in DuckDB
-- ================================================================
-- Question : Does telling DuckDB you only need one column change the work in a
--            column store? Which forms can be answered from metadata?
-- Predict  : - count(*) uses table/Parquet metadata -> almost no data read.
--            - count(l_comment): DuckDB can use Parquet null-count statistics
--              when the column is non-null -> also metadata-only.
--            - sum(l_extendedprice): must read the l_extendedprice column
--              chunks -> Data Read proportional to that one column.
--            Compare rowstore E1.3 where all three read the heap.
-- Metric   : EXPLAIN ANALYZE -> Data Read, Row Groups Scanned, scan
--            projections, Total Time.
-- Lesson   : Column stores can push down counts and min/max/statistics into
--            metadata; sums need the actual column bytes but only that column.
--            Row store: count(*), count(col), sum(col) all touch the same
--            heap pages.
-- Run      : make duck-file FILE=sql/colstore/m1_e3_count.sql
-- ================================================================

SELECT '=== 1) count(*) on Parquet' AS step;
EXPLAIN ANALYZE
SELECT count(*) FROM lineitem_parquet;

SELECT '=== 2) count(l_comment) on Parquet' AS step;
EXPLAIN ANALYZE
SELECT count(l_comment) FROM lineitem_parquet;

SELECT '=== 3) sum(l_extendedprice) on Parquet' AS step;
EXPLAIN ANALYZE
SELECT sum(l_extendedprice) FROM lineitem_parquet;
