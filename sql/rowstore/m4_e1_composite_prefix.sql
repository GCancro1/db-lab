-- ================================================================
-- M4 · E4.1 — Composite index: leftmost prefix rule
-- ================================================================
-- Question : With an index on (o_custkey, o_orderdate), which predicates can
--            use it efficiently?
-- Predict  : before running, for each query write "good / bad / skip-scan":
--            A) WHERE o_custkey = 3451                    (leftmost only)
--            B) WHERE o_orderdate in Mar 1995             (second only)
--            C) WHERE o_custkey = 3451 AND o_orderdate = D (both equality)
--            D) WHERE o_custkey = 3451 AND o_orderdate in 1997 (eq + range)
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Index Cond, node type, Buffers,
--            Execution Time, rows.
-- Lesson   : Leftmost equality narrows the index to one key range; range
--            columns come last. PG 18 can use B-tree "skip scan" for a
--            missing leading column, but it has to skip through many leaf
--            pages (thousands of buffers) instead of seeking directly.
--            Reversed index (date, custkey) makes B cheap: compare below.
-- Run      : make psql-file FILE=sql/rowstore/m4_e1_composite_prefix.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_orders_cust_date;
DROP INDEX IF EXISTS idx_orders_date_cust;
CREATE INDEX idx_orders_cust_date ON orders(o_custkey, o_orderdate);
ANALYZE orders;

\echo === A) Leftmost equality only (o_custkey = 3451): good
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey, o_orderdate FROM orders WHERE o_custkey = 3451;

\echo === C) Both equality (o_custkey = 3451 AND o_orderdate = 1992-01-11): good
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey
FROM orders
WHERE o_custkey = 3451 AND o_orderdate = DATE '1992-01-11';

\echo === D) Leftmost equality + second range (1997): good
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey, o_orderdate
FROM orders
WHERE o_custkey = 3451
  AND o_orderdate >= DATE '1997-01-01'
  AND o_orderdate <  DATE '1998-01-01';

\echo === B) Second column only (o_orderdate Mar 1995): PG18 skip scan, many buffers
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === B2) Same query with reversed index (o_orderdate, o_custkey): few buffers
DROP INDEX idx_orders_cust_date;
CREATE INDEX idx_orders_date_cust ON orders(o_orderdate, o_custkey);
ANALYZE orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

DROP INDEX idx_orders_date_cust;
