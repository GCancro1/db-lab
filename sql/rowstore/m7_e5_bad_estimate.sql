-- ================================================================
-- M7 · E7.5 — Bad estimate -> Nested Loop with tens of thousands of loops
-- ================================================================
-- Question : How can a non-sargable predicate cause a join strategy disaster?
-- Predict  : - extract(year FROM o_orderdate) = 1995 hides column statistics
--              (generic 0.5% selectivity), so the planner estimates only a few
--              thousand matching orders instead of ~76k/year and ~914k joined
--              lineitem rows. It may choose Nested Loop with many inner index
--              probes.
--            - Rewrite as half-open date range -> accurate order estimate,
--              same true row count, different plan shape maybe.
--            - Compare enabling/disabling nested loop to see the join-strategy
--              cost difference: rewrite makes the estimate accurate and lets
--              the planner choose a Hash Join for the 1995 orders.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> est vs actual rows, join node,
--            loops on inner index scan, Buffers, Execution Time.
-- Lesson   : Estimates decide join strategy. Non-sargable predicates cause
--            huge estimate errors and can pick nested loops whose inner side
--            runs tens of thousands of times. Fix predicates first (rewrite
--            to ranges); then check stats/join strategy. An accurate estimate
--            doesn't always change the strategy (nested loop + PK index can
--            still be fine), but it removes the blind guess.
-- Run      : make psql-file FILE=sql/rowstore/m7_e5_bad_estimate.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Function on date column: bad estimate, watch estimated rows
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM orders o
JOIN lineitem l ON l.l_orderkey = o.o_orderkey
WHERE extract(year FROM o.o_orderdate) = 1995;

\echo === 2) Rewrite as a sargable range: accurate estimate, same result
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM orders o
JOIN lineitem l ON l.l_orderkey = o.o_orderkey
WHERE o.o_orderdate >= DATE '1995-01-01'
  AND o.o_orderdate <  DATE '1996-01-01';

\echo === 3) Same range query with nested loop disabled: what does hash cost?
SET enable_nestloop = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM orders o
JOIN lineitem l ON l.l_orderkey = o.o_orderkey
WHERE o.o_orderdate >= DATE '1995-01-01'
  AND o.o_orderdate <  DATE '1996-01-01';
RESET enable_nestloop;
