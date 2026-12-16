-- ================================================================
-- M9 · E9.2 — COUNT(DISTINCT) vs approx_count_distinct (DuckDB)
-- ================================================================
-- Question : How do exact and approximate distinct counts differ in plan,
--            speed, and accuracy?
-- Predict  : - Exact COUNT(DISTINCT l_partkey) builds a hash aggregate over
--              all 6M rows -> 200k groups; approx_count_distinct uses a
--              HyperLogLog-style sketch with fixed small state per thread ->
--              much less aggregation work, same column bytes read, small
--              approximation error.
--            - Compare l_partkey (200k distinct) vs l_orderkey (1.5M distinct);
--              exact cost scales with distinct cardinality, approximate cost
--              depends mostly on input rows/bytes.
-- Metric   : EXPLAIN ANALYZE -> operator (Hash Group By vs approx aggregate),
--            Data Read, Total Time; compare exact vs approximate result values.
-- Lesson   : Approximate distinct counts trade a few percent error for much
--            less memory/time when cardinality is high; exact counts need
--            per-distinct-value state (PG E9.2 only has exact). Choose based
--            on whether the business needs exact counts or estimates.
-- Run      : make duck-file FILE=sql/colstore/m9_e2_count_distinct.sql
-- ================================================================

SELECT '=== 1) exact count(DISTINCT l_partkey) ===' AS step;
EXPLAIN ANALYZE
SELECT count(DISTINCT l_partkey) FROM lineitem_parquet;

SELECT '=== 2) approximate approx_count_distinct(l_partkey) ===' AS step;
EXPLAIN ANALYZE
SELECT approx_count_distinct(l_partkey) FROM lineitem_parquet;

SELECT '=== 3) exact count(DISTINCT l_orderkey) ===' AS step;
EXPLAIN ANALYZE
SELECT count(DISTINCT l_orderkey) FROM lineitem_parquet;

SELECT '=== 4) approximate approx_count_distinct(l_orderkey) ===' AS step;
EXPLAIN ANALYZE
SELECT approx_count_distinct(l_orderkey) FROM lineitem_parquet;

SELECT '=== 5) Compare answers side by side ===' AS step;
SELECT count(DISTINCT l_partkey)   AS exact_partkey,
       approx_count_distinct(l_partkey) AS approx_partkey,
       count(DISTINCT l_orderkey)  AS exact_orderkey,
       approx_count_distinct(l_orderkey) AS approx_orderkey
FROM lineitem_parquet;
