-- ================================================================
-- M6 · E6.1 — Partition orders by month on o_orderdate (Postgres)
-- ================================================================
-- Question : What does range partitioning buy when the predicate uses the
--            partition key, and what does it cost when it doesn't?
-- Predict  : - Query on o_orderdate for March 1995 -> planner prunes to ONE
--              partition (Append has just one child), buffers drop from a full
--              table scan (~26,900 pages) to ~350 pages.
--            - Query on o_custkey (not the partition key) -> Append over ALL
--              84 monthly partitions; same data touched, plus planning time
--              grows with partition count.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> Plan tree (how many partitions
--            appear), Buffers shared hit/read, Planning Time, Execution Time.
-- Lesson   : Partitioning is a coarse split for pruning + lifecycle, not an
--            index. It helps only predicates on the partition key; other
--            columns pay the planning/append overhead with no pruning.
-- Run      : make psql-file FILE=sql/rowstore/m6_e1_partition_key.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

DROP TABLE IF EXISTS orders_part_month CASCADE;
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

\echo === Setup: parent has 84 monthly partitions, 1.5M rows
SELECT count(*) AS partitions
FROM pg_inherits
WHERE inhparent = 'orders_part_month'::regclass;

\echo === 1) Base orders: date range (Mar 1995) = full table scan
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 2) Partitioned: same date range -> one partition pruned in
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM orders_part_month
WHERE o_orderdate >= DATE '1995-03-01' AND o_orderdate < DATE '1995-04-01';

\echo === 3) Base orders: non-key predicate o_custkey = 3451
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM orders WHERE o_custkey = 3451;

\echo === 4) Partitioned: non-key predicate -> Append touches all partitions
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM orders_part_month WHERE o_custkey = 3451;

DROP TABLE orders_part_month CASCADE;
