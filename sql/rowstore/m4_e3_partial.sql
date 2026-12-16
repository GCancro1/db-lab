-- ================================================================
-- M4 · E4.3 — Partial index on the hot subset
-- ================================================================
-- Question : Can a smaller index that only covers `o_orderstatus = 'P'` be
--            cheaper for that subset — and what happens to other queries?
-- Predict  : - Matching query (status='P' + date range) -> Index Only Scan on a
--              tiny partial index (only ~38.5k pending orders, 1995-02..06),
--              far fewer buffers than scanning orders.
--            - Query without the status predicate -> Seq Scan; the partial
--              index cannot represent missing rows, so it is unusable.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> node, Buffers, rows, Execution Time;
--            partial vs full index size (pg_relation_size).
-- Lesson   : Partial indexes shrink size + maintenance for a known hot
--            predicate, but the predicate must appear in every query you want
--            them to help. Good for status='OPEN', recent dates, etc.
-- Run      : make psql-file FILE=sql/rowstore/m4_e3_partial.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_orders_pending_date;
DROP INDEX IF EXISTS idx_orders_date_full;

\echo === 1) Create partial index on pending orders only
CREATE INDEX idx_orders_pending_date ON orders(o_orderdate)
  WHERE o_orderstatus = 'P';
ANALYZE orders;

\echo === 2) Matching query: status predicate present -> tiny index-only scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders
WHERE o_orderstatus = 'P'
  AND o_orderdate >= DATE '1992-01-01'
  AND o_orderdate <  DATE '1999-01-01';

\echo === 3) Missing status predicate: partial index unusable -> Seq Scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders
WHERE o_orderdate >= DATE '1992-01-01'
  AND o_orderdate <  DATE '1999-01-01';

\echo === 4) Size comparison: partial index vs full-orderdate index
CREATE INDEX idx_orders_date_full ON orders(o_orderdate);
SELECT
  pg_size_pretty(pg_relation_size('idx_orders_pending_date')) AS partial_idx,
  pg_size_pretty(pg_relation_size('idx_orders_date_full'))    AS full_idx;

DROP INDEX idx_orders_pending_date;
DROP INDEX idx_orders_date_full;
