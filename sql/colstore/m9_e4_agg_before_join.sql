-- ================================================================
-- M9 · E9.4 — Aggregate before joining (DuckDB)
-- ================================================================
-- Question : Does pre-aggregating lineitem to per-part revenue (200k rows)
--            before joining part speed up brand revenue vs join-then-aggregate?
-- Predict  : - Query 1 joins 6M lineitem rows to 200k part rows, then groups
--              to 25 brands.
--            - Query 2 groups 6M lineitem rows to 200k partkeys (Hash Group By
--              with 200k groups) first, then joins 200k rows to part and
--              groups to 25 brands. It shrinks the join input, but adds a
--              high-cardinality aggregation over 6M rows; predict whether the
--              join was expensive enough to make that worthwhile.
-- Metric   : EXPLAIN ANALYZE -> operator tree, rows in/out per operator
--            (Hash Join vs Hash Group By), Data Read, Total Time.
-- Lesson   : Same lesson as Postgres E9.4: pre-aggregation only wins if it
--            removes work that outweighs its own grouping cost. A column-store
--            hash join on unique part keys is already cheap; grouping 6M rows
--            to 200k keys can dominate. Always measure both shapes.
-- Run      : make duck-file FILE=sql/colstore/m9_e4_agg_before_join.sql
-- ================================================================

SELECT '=== 1) Join first, then aggregate to brand (25 groups) ===' AS step;
EXPLAIN ANALYZE
SELECT p.p_brand, sum(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM lineitem l
JOIN part p ON l.l_partkey = p.p_partkey
GROUP BY p.p_brand
ORDER BY revenue DESC;

SELECT '=== 2) Pre-aggregate to partkey (200k groups), then join ===' AS step;
EXPLAIN ANALYZE
WITH li AS (
  SELECT l_partkey,
         sum(l_extendedprice * (1 - l.l_discount)) AS revenue
  FROM lineitem l
  GROUP BY l_partkey
)
SELECT p.p_brand, sum(li.revenue) AS revenue
FROM li
JOIN part p ON li.l_partkey = p.p_partkey
GROUP BY p.p_brand
ORDER BY revenue DESC;
