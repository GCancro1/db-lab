-- ================================================================
-- M5 · E5.4 — Cluster-order prefix matters
-- ================================================================
-- Question : lineitem_sorted_flag_shipdate is sorted by
--            (l_returnflag, l_shipdate, l_orderkey). Which filters can its
--            zone maps prune, and which lose pruning?
-- Predict  : - l_returnflag = 'R' -> cluster order leading column: only the
--              row groups for 'R' need scanning (~13/49), Data Read ~1.4MB
--              instead of ~6MB unsorted.
--            - l_shipdate month alone -> second column without the leading
--              column: every l_returnflag block has its own shipdate-sorted
--              row groups, so pruning is partial (a few groups, one per flag
--              block) instead of the 1/49 you get from a file globally sorted
--              by shipdate.
--            - l_returnflag = 'R' AND l_shipdate month -> both prefix columns
--              line up -> very few row groups (3/49 in this data), fewest rows.
-- Metric   : EXPLAIN ANALYZE -> Row Groups Scanned, rows out, Data Read,
--            Total Time. Compare with lineitem_sorted for shipdate alone.
-- Lesson   : Like a composite B-tree, clustering order has a leftmost-prefix
--            effect: leading columns prune well; trailing columns alone prune
--            less or not at all. Choose the sort order by the predicates that
--            matter most. Stats are block-level, so it's still no random IO.
-- Run      : make duck-file FILE=sql/colstore/m5_e4_cluster_prefix.sql
-- ================================================================

SELECT '=== 1) Unsorted file: returnflag R scans all 49 row groups ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_parquet
WHERE l_returnflag = 'R';

SELECT '=== 2) Cluster by (returnflag, shipdate): leading column prunes ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_flag_sorted
WHERE l_returnflag = 'R';

SELECT '=== 3) Trailing column alone (shipdate month) on flag-sorted file ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_flag_sorted
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 4) Comparison: globally shipdate-sorted file prunes to 1/49 ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_sorted
WHERE l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';

SELECT '=== 5) Leading + second column together (R + March 1995) ===' AS step;
EXPLAIN ANALYZE
SELECT count(*), sum(l_quantity)
FROM lineitem_flag_sorted
WHERE l_returnflag = 'R'
  AND l_shipdate >= DATE '1995-03-01'
  AND l_shipdate <  DATE '1995-04-01';
