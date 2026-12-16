-- ================================================================
-- M4 · E4.2 — Index column order is also a sort order
-- ================================================================
-- Question : Can an index satisfy ORDER BY ... LIMIT without a Sort node?
--            What happens when the index columns are reversed, or when you
--            use two single-column indexes instead of one composite?
-- Predict  : - (o_custkey, o_orderdate) + WHERE o_custkey=? ORDER BY o_orderdate DESC
--              LIMIT 10 -> Index Scan Backward, no Sort, ~10 rows touched.
--            - Reversed index (o_orderdate, o_custkey) -> still can produce
--              order but must skip entries for other customers -> many more
--              buffers for the same 10 rows (or a Sort node).
--            - Two single-column indexes -> BitmapAnd/Bitmap Heap + top-N Sort.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> presence of Sort node, scan node,
--            Buffers, rows, Execution Time.
-- Lesson   : Equality columns first let the index deliver sorted order on the
--            next column; direction can be forward/backward. One well-ordered
--            composite index beats two single-column indexes for filter+order.
-- Run      : make psql-file FILE=sql/rowstore/m4_e2_order_by.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_orders_cust_date;
DROP INDEX IF EXISTS idx_orders_date_cust;
DROP INDEX IF EXISTS idx_orders_cust;
DROP INDEX IF EXISTS idx_orders_date;

\echo === 1) Composite (o_custkey, o_orderdate): no Sort node
CREATE INDEX idx_orders_cust_date ON orders(o_custkey, o_orderdate);
ANALYZE orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey, o_orderdate
FROM orders
WHERE o_custkey = 3451
ORDER BY o_orderdate DESC
LIMIT 10;

\echo === 2) Reversed composite (o_orderdate, o_custkey): skips many entries
DROP INDEX idx_orders_cust_date;
CREATE INDEX idx_orders_date_cust ON orders(o_orderdate, o_custkey);
ANALYZE orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey, o_orderdate
FROM orders
WHERE o_custkey = 3451
ORDER BY o_orderdate DESC
LIMIT 10;
DROP INDEX idx_orders_date_cust;

\echo === 3) Two single-column indexes: Bitmap + top-N Sort
CREATE INDEX idx_orders_cust ON orders(o_custkey);
CREATE INDEX idx_orders_date ON orders(o_orderdate);
ANALYZE orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT o_orderkey, o_orderdate
FROM orders
WHERE o_custkey = 3451
  AND o_orderdate >= DATE '1995-01-01'
ORDER BY o_orderdate DESC
LIMIT 10;

DROP INDEX idx_orders_cust;
DROP INDEX idx_orders_date;
