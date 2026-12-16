-- ================================================================
-- M7 · E7.2 — Does the join key need an index?
-- ================================================================
-- Question : Hash joins don't need an index on the join key. When does adding
--            one change the plan, and by how much?
-- Predict  : - Baseline: orders.o_custkey is intentionally unindexed. Filter
--              customer to one row (c_custkey = 3451), join orders: the
--              optimizer needs orders rows for this customer, but without an
--              index it must scan all of orders (parallel seq scan), then sort.
--            - Add idx_orders_custkey ON orders(o_custkey): the customer row
--              drives a Nested Loop into a Bitmap/Index Scan on orders; only
--              ~41 matching rows and a few pages are touched.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> join node, loops, scan node on
--            orders, Buffers, Execution Time.
-- Lesson   : A hash join scans/index-scans both inputs and is index-agnostic
--            on the join key. A nested loop join needs an index on the inner
--            side's join key or it degrades to a full scan per outer row/full
--            scan. Indexing FK columns helps selective lookups along the join,
--            and usually helps deletes/updates of parents too (cascades).
-- Run      : make psql-file FILE=sql/rowstore/m7_e2_join_key_index.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_orders_custkey;

\echo === 1) Without index on orders.o_custkey: full scan of orders
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.o_orderkey, o.o_orderdate, o.o_totalprice
FROM customer c
JOIN orders o ON o.o_custkey = c.c_custkey
WHERE c.c_custkey = 3451
ORDER BY o.o_orderdate;

\echo === 2) Add index on orders(o_custkey)
CREATE INDEX idx_orders_custkey ON orders(o_custkey);
ANALYZE orders;

\echo === 2) With index: nested loop + bitmap/index scan on orders
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.o_orderkey, o.o_orderdate, o.o_totalprice
FROM customer c
JOIN orders o ON o.o_custkey = c.c_custkey
WHERE c.c_custkey = 3451
ORDER BY o.o_orderdate;

DROP INDEX idx_orders_custkey;
