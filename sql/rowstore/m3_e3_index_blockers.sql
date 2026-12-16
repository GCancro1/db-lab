-- ================================================================
-- M3 · E3.3 — What blocks an index?
-- ================================================================
-- Question : Which rewrites keep an index usable, and what makes a B-tree
--            index useless?
-- Predict  : before running, decide for each query whether the index can help:
--            1) date_trunc('month', l_shipdate) = DATE '1995-03-01'
--            2) l_shipdate::text LIKE '1995-03%'
--            3) l_returnflag = 'N'  (index exists, but low cardinality)
--            4) leading wildcard LIKE '%12345' on customer.c_name
--            5) prefix LIKE 'Customer#000012345%' (collation caveat!)
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Index Cond vs Filter, scan node,
--            Buffers, Rows Removed by Filter, Execution Time.
-- Lesson   : 1) Wrapping the column in a function/cast makes the predicate
--              non-sargable for a plain column index; rewrite as a range
--              predicate, or create an expression index matching the
--              expression exactly.
--            2) Low-cardinality columns (3 return flags) match too many rows
--              for an index to beat a sequential scan.
--            3) Leading wildcard cannot use a B-tree prefix search.
--            4) In this DB's en_US.utf8 collation, LIKE prefix needs an index
--              with COLLATE "C" to use the B-tree prefix optimization.
-- Run      : make psql-file FILE=sql/rowstore/m3_e3_index_blockers.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP INDEX IF EXISTS idx_lineitem_shipdate;
DROP INDEX IF EXISTS idx_lineitem_returnflag;
DROP INDEX IF EXISTS idx_lineitem_month_expr;
DROP INDEX IF EXISTS idx_customer_name_c;

CREATE INDEX idx_lineitem_shipdate ON lineitem(l_shipdate);
CREATE INDEX idx_lineitem_returnflag ON lineitem(l_returnflag);
ANALYZE lineitem;

\echo === 1a) Function on indexed column -> index unusable
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE date_trunc('month', l_shipdate) = DATE '1995-03-01';

\echo === 1b) Rewrite as range -> Bitmap/Index scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

\echo === 1c) Expression index matching the exact expression
-- Cast to timestamp without time zone explicitly: date_trunc(text, timestamp)
-- is IMMUTABLE; date_trunc(text, timestamptz) is only STABLE because of the
-- session timezone, so it cannot be indexed.
CREATE INDEX idx_lineitem_month_expr
  ON lineitem ((date_trunc('month', l_shipdate::timestamp)));
ANALYZE lineitem;
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE date_trunc('month', l_shipdate::timestamp) = TIMESTAMP '1995-03-01 00:00:00';
DROP INDEX idx_lineitem_month_expr;

\echo === 2a) Cast to text -> index unusable
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate::text LIKE '1995-03%';

\echo === 2b) Range rewrite -> index usable
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_shipdate >= DATE '1995-03-01' AND l_shipdate < DATE '1995-04-01';

\echo === 3) Low selectivity: l_returnflag='N' (~50% of rows), even with index
EXPLAIN (ANALYZE, BUFFERS)
SELECT SUM(l_extendedprice * (1 - l_discount))
FROM lineitem
WHERE l_returnflag = 'N';

DROP INDEX idx_lineitem_returnflag;

DROP INDEX IF EXISTS idx_customer_name_default;
DROP INDEX IF EXISTS idx_customer_name_c;

\echo === 4a) Prefix LIKE with default-collation index (en_US.utf8) -> Seq Scan
CREATE INDEX idx_customer_name_default ON customer(c_name);
ANALYZE customer;
EXPLAIN (ANALYZE, BUFFERS)
SELECT c_custkey, c_name FROM customer WHERE c_name LIKE 'Customer#000012345%';
DROP INDEX idx_customer_name_default;

\echo === 4b) Same index with COLLATE "C" -> Index Scan (prefix ranges work)
CREATE INDEX idx_customer_name_c ON customer(c_name COLLATE "C");
ANALYZE customer;
EXPLAIN (ANALYZE, BUFFERS)
SELECT c_custkey, c_name
FROM customer
WHERE c_name COLLATE "C" LIKE 'Customer#000012345%';

\echo === 4c) Leading wildcard cannot use B-tree prefix search even with C index
EXPLAIN (ANALYZE, BUFFERS)
SELECT c_custkey, c_name FROM customer WHERE c_name LIKE '%12345';

DROP INDEX idx_customer_name_c;
DROP INDEX idx_lineitem_shipdate;
