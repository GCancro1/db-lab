-- ================================================================
-- M3 · E3.4 — Index-only scan, INCLUDE columns, and the visibility map
-- ================================================================
-- Question : Can a query be answered from the index alone, without reading
--            the heap? What forces heap fetches back in?
-- Predict  : - Plain index on (l_shipdate) with SUM(price, discount) must fetch
--              heap pages for those columns -> Bitmap Heap Scan / Index Scan.
--            - Covering index (l_shipdate) INCLUDE (l_extendedprice, l_discount)
--              can return values straight from the index -> Index Only Scan
--              with Heap Fetches: 0 if all pages are marked all-visible.
--            - An UPDATE dirties pages; the visibility map no longer marks them
--              all-visible -> Heap Fetches > 0 and time jumps until VACUUM.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> node, Buffers, Heap Fetches,
--            Execution Time.
-- Lesson   : Index-only scans depend on the visibility map (vacuum/autovacuum).
--            INCLUDE adds payload columns to the leaf entries (bigger index,
--            more write cost) and removes heap fetches for covered columns.
-- Run      : make psql-file FILE=sql/rowstore/m3_e4_index_only.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_lineitem_shipdate;
DROP INDEX IF EXISTS idx_lineitem_shipdate_cover;
DROP INDEX IF EXISTS idx_lineitem_shipdate_include;

\echo === 1) Plain index on l_shipdate: must visit heap for price/discount
CREATE INDEX idx_lineitem_shipdate ON lineitem(l_shipdate);
ANALYZE lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';
DROP INDEX idx_lineitem_shipdate;

\echo === 2) Covering index with INCLUDE: Index Only Scan
CREATE INDEX idx_lineitem_shipdate_include
  ON lineitem(l_shipdate) INCLUDE (l_extendedprice, l_discount);
ANALYZE lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

\echo === 3) Dirty pages: UPDATE same values (no logical change, but new tuples)
UPDATE lineitem SET l_shipdate = l_shipdate
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

\echo === 4) VACUUM restores the visibility map -> heap fetches drop back
VACUUM lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

DROP INDEX idx_lineitem_shipdate_include;
