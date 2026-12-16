-- ================================================================
-- M9 · E9.1 — Hash aggregate: low-cardinality vs high-cardinality groups
-- ================================================================
-- Question : What determines whether GROUP BY runs in memory or spills, and
--            how does group cardinality change the cost?
-- Predict  : - GROUP BY l_returnflag, l_linestatus (4 groups): tiny hash table,
--              memory 32kB, no spill, fast.
--            - GROUP BY l_partkey (200k groups): much larger hash state; with
--              default work_mem it may still spill or approach memory limit.
--            - GROUP BY l_orderkey (1.5M groups): bigger still; dropping
--              work_mem to 1MB forces multi-batch HashAggregate + external
--              merge Sort to disk.
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> GroupAggregate/Sort node,
--            Batches, Memory Usage, Disk Usage, temp read/written, Buffers,
--            Execution Time.
-- Lesson   : Aggregation cost = rows in + number of groups (hash table size)
--            + memory. Low-cardinality grouping is cheap; high-cardinality
--            grouping is sort/spill-bound. work_mem is per node/worker, so
--            parallel plans multiply it.
-- Run      : make psql-file FILE=sql/rowstore/m9_e1_hash_aggregate.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Low cardinality: 4 groups
EXPLAIN (ANALYZE, BUFFERS)
SELECT l_returnflag, l_linestatus, count(*), sum(l_quantity)
FROM lineitem
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

\echo === 2) High cardinality: 200k groups (default work_mem)
EXPLAIN (ANALYZE, BUFFERS)
SELECT l_partkey, count(*)
FROM lineitem
GROUP BY l_partkey;

\echo === 3) Same query with work_mem = 1MB: batches + disk
SET work_mem = '1MB';
EXPLAIN (ANALYZE, BUFFERS)
SELECT l_partkey, count(*)
FROM lineitem
GROUP BY l_partkey;
RESET work_mem;

\echo === 4) Even higher cardinality (~1.5M groups), work_mem = 1MB
SET work_mem = '1MB';
EXPLAIN (ANALYZE, BUFFERS)
SELECT l_orderkey, count(*)
FROM lineitem
GROUP BY l_orderkey;
RESET work_mem;
