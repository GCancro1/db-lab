-- ================================================================
-- M7 · E7.3 — Filter early: pushdown and join order by selectivity
-- ================================================================
-- Question : Does writing the filter in an outer WHERE vs inside subqueries
--            change the plan? Can the planner push filters below the join?
-- Predict  : - Query 1: join then filter in outer WHERE. The optimizer should
--              push both predicates below the join (Filter on each scan) and
--              choose the smaller filtered side first.
--            - Query 2: explicit filtered derived tables should produce the
--              same plan/near-identical counters.
--            - Query 3: MATERIALIZED CTE forces each side to be materialized
--              as a fence, which can change the plan/shape (but still filters
--              before the join). Compare buffers/time, don't assume.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> where Filter/Index Cond appear,
--            join type, loops, Buffers, Execution Time.
-- Lesson   : SQL is declarative; the optimizer usually rewrites "join then
--            filter" into "filter then join" for you. Verify in the plan with
--            predicate placement and actual rows at each node. Materialized
--            CTEs are barriers: useful to force a plan, but can block
--            pushdown/join reordering.
-- Run      : make psql-file FILE=sql/rowstore/m7_e3_filter_pushdown.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Join then filter (outer WHERE)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem l
JOIN orders o ON l.l_orderkey = o.o_orderkey
WHERE o.o_orderdate >= DATE '1998-01-01'
  AND o.o_orderdate <  DATE '1998-02-01'
  AND l.l_shipdate >= DATE '1998-01-01';

\echo === 2) Filter then join (explicit filtered subqueries)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM (SELECT * FROM lineitem WHERE l_shipdate >= DATE '1998-01-01') l
JOIN (
  SELECT * FROM orders
  WHERE o_orderdate >= DATE '1998-01-01'
    AND o_orderdate <  DATE '1998-02-01'
) o ON l.l_orderkey = o.o_orderkey;

\echo === 3) MATERIALIZED CTE fence: compare plan shape and timings
EXPLAIN (ANALYZE, BUFFERS)
WITH l AS MATERIALIZED (
  SELECT * FROM lineitem WHERE l_shipdate >= DATE '1998-01-01'
),
o AS MATERIALIZED (
  SELECT * FROM orders
  WHERE o_orderdate >= DATE '1998-01-01'
    AND o_orderdate <  DATE '1998-02-01'
)
SELECT count(*)
FROM l JOIN o ON l.l_orderkey = o.o_orderkey;
