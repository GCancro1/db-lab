-- ================================================================
-- M6 · E6.2 — Too many partitions? 84 monthly vs 7 yearly
-- ================================================================
-- Question : What is the cost of finer partitioning when querying?
-- Predict  : - Constant date-range query on March 1995:
--              monthly -> 1 small partition (~19.3k rows) scanned;
--              yearly  -> 1 larger partition (~214k rows) scanned.
--            - Planning time: monthly should be higher (more partitions to
--              consider/lock), especially for non-key queries that touch all
--              partitions.
--            - Non-key query: both read 1.5M rows, but monthly pays more
--              planning overhead + more per-partition scans/indexes.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Planning Time vs Execution Time,
--            buffers, and partition/index sizes.
-- Lesson   : Granularity is a tradeoff: finer partitions prune more rows for
--            key-range queries, but multiply planning work, file/relation
--            count, and small-index overhead. Partition by the coarsest key
--            that still prunes enough of the big scans. (Daily = 2,555
--            partitions at SF=1; try it as a stretch if curious, but expect
--            planning time to grow further.)
-- Run      : make psql-file FILE=sql/rowstore/m6_e2_granularity.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP TABLE IF EXISTS orders_part_month CASCADE;
DROP TABLE IF EXISTS orders_part_year CASCADE;

CREATE TABLE orders_part_month (LIKE orders INCLUDING DEFAULTS)
  PARTITION BY RANGE (o_orderdate);
DO $$
DECLARE d date := DATE '1992-01-01';
BEGIN
  WHILE d < DATE '1999-01-01' LOOP
    EXECUTE format(
      'CREATE TABLE orders_part_month_%s PARTITION OF orders_part_month
         FOR VALUES FROM (%L) TO (%L)',
      to_char(d, 'YYYY_MM'), d, (d + INTERVAL '1 month')::date);
    d := (d + INTERVAL '1 month')::date;
  END LOOP;
END $$;
INSERT INTO orders_part_month SELECT * FROM orders;
ANALYZE orders_part_month;

CREATE TABLE orders_part_year (LIKE orders INCLUDING DEFAULTS)
  PARTITION BY RANGE (o_orderdate);
DO $$
DECLARE d date := DATE '1992-01-01';
BEGIN
  WHILE d < DATE '1999-01-01' LOOP
    EXECUTE format(
      'CREATE TABLE orders_part_year_%s PARTITION OF orders_part_year
         FOR VALUES FROM (%L) TO (%L)',
      to_char(d, 'YYYY'), d, (d + INTERVAL '1 year')::date);
    d := (d + INTERVAL '1 year')::date;
  END LOOP;
END $$;
INSERT INTO orders_part_year SELECT * FROM orders;
ANALYZE orders_part_year;

-- Local indexes on a non-key column (same logical index on both layouts).
CREATE INDEX idx_opm_cust ON orders_part_month(o_custkey);
CREATE INDEX idx_opy_cust ON orders_part_year(o_custkey);
ANALYZE orders_part_month;
ANALYZE orders_part_year;

\echo === Partition counts
SELECT 'monthly' AS layout, count(*) AS partitions
FROM pg_inherits WHERE inhparent = 'orders_part_month'::regclass
UNION ALL
SELECT 'yearly', count(*)
FROM pg_inherits WHERE inhparent = 'orders_part_year'::regclass;

\echo === 1) Monthly: March 1995 (prunes to one ~19k-row partition)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*)
FROM orders_part_month
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 2) Yearly: March 1995 (prunes to one ~214k-row partition)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*)
FROM orders_part_year
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 3) Non-key query: monthly (planning over 84 partitions)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM orders_part_month WHERE o_custkey = 3451;

\echo === 4) Non-key query: yearly (planning over 7 partitions)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM orders_part_year WHERE o_custkey = 3451;

\echo === 5) Sizes: partitioned heap total and local index total
SELECT
  'monthly' AS layout,
  pg_size_pretty(sum(pg_relation_size(c.oid)) FILTER (WHERE c.relkind = 'r')) AS heap_total,
  pg_size_pretty(sum(pg_relation_size(c.oid)) FILTER (WHERE c.relkind = 'i')) AS index_total
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname LIKE 'orders_part_month_%'
UNION ALL
SELECT
  'yearly',
  pg_size_pretty(sum(pg_relation_size(c.oid)) FILTER (WHERE c.relkind = 'r')),
  pg_size_pretty(sum(pg_relation_size(c.oid)) FILTER (WHERE c.relkind = 'i'))
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relname LIKE 'orders_part_year_%';

DROP TABLE orders_part_month CASCADE;
DROP TABLE orders_part_year CASCADE;
