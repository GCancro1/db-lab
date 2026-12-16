-- ================================================================
-- M1 · E1.2 — Projection: SELECT * vs a few columns (Postgres)
-- ================================================================
-- Question : Does selecting fewer columns reduce page reads in a row store?
-- Predict  : run this BEFORE sql/colstore/m1_e2_projection.sql.
--            - Will Buffers change between SELECT * and 3 columns?
--            - What WILL change? (hint: tuple width in the plan, bytes sent)
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Buffers (hit/read), width=,
--            vs pg_column_size rows.
-- Observe  : 1) SELECT *        -> seq scan, wide rows, same ~heap pages
--            2) 3 columns       -> seq scan, same page reads, narrower rows
--            3) average tuple bytes for the two shapes
-- Lesson   : Row store's unit of cost is the page (rows sit together, packed
--            into 8 KB pages). Dropping unused columns saves transfer/memory
--            and makes rows narrower, but does NOT skip pages the way column
--            pruning does in a column store. (Covering index is the exception —
--            see M3 E3.4.)
-- Note     : EXPLAIN ANALYZE excludes result rendering/transfer to your client.
--            In interactive psql try `\timing on` with `\o /dev/null` around
--            the two queries and compare; or compare output sizes.
-- Run      : make psql-file FILE=sql/rowstore/m1_e2_projection.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) All columns
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM lineitem;

\echo === 2) Three columns
EXPLAIN (ANALYZE, BUFFERS)
SELECT l_orderkey, l_shipdate, l_extendedprice FROM lineitem;

\echo === 3) Average tuple bytes (first 10,000 rows)
SELECT round(avg(pg_column_size(t))) AS avg_row_bytes
FROM (SELECT * FROM lineitem LIMIT 10000) t;

SELECT round(avg(pg_column_size(t))) AS avg_3col_bytes
FROM (
  SELECT l_orderkey, l_shipdate, l_extendedprice
  FROM lineitem LIMIT 10000
) t;
