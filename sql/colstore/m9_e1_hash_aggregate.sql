-- ================================================================
-- M9 · E9.1 — Hash aggregate in DuckDB: low vs high cardinality, spill
-- ================================================================
-- Question : How does group cardinality change DuckDB's aggregate cost, and
--            what happens when the hash table exceeds memory_limit?
-- Predict  : - GROUP BY (l_returnflag, l_linestatus) (4 groups): Perfect Hash
--              Group By, tiny state, reads only needed columns.
--            - GROUP BY l_partkey (200k groups): Hash Group By, more hash
--              state/time.
--            - GROUP BY l_orderkey (1.5M groups): larger state; with a low
--              memory_limit it should spill to temp_directory and show Data
--              Written.
-- Metric   : EXPLAIN ANALYZE -> Group/Perfect Hash Group By node, groups/rows
--            out, Data Read/Data Written/Total Time; compare PG Batches/Disk.
-- Lesson   : Aggregate cost grows with groups (hash table size) and memory.
--            DuckDB's vectorized hash aggregation maintains state per group;
--            when memory_limit is hit it spills partitions to disk. Low-card
--            aggregation is nearly free compared with the scan; high-card is
--            state-heavy.
-- Run      : make duck-file FILE=sql/colstore/m9_e1_hash_aggregate.sql
-- ================================================================

-- Must be set before any temp directory is used in this DuckDB session.
SET temp_directory = 'data/tmp';

SELECT '=== 1) Low cardinality: 4 groups (Perfect Hash Group By) ===' AS step;
EXPLAIN ANALYZE
SELECT l_returnflag, l_linestatus, count(*), sum(l_quantity)
FROM lineitem
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

SELECT '=== 2) 200k groups: l_partkey ===' AS step;
EXPLAIN ANALYZE
SELECT l_partkey, count(*)
FROM lineitem
GROUP BY l_partkey;

SELECT '=== 3) 1.5M groups: l_orderkey ===' AS step;
EXPLAIN ANALYZE
SELECT l_orderkey, count(*)
FROM lineitem
GROUP BY l_orderkey;

SELECT '=== 4) Low memory_limit = 32MB: high-card group spills ===' AS step;
SET memory_limit = '32MB';
SET threads = 2;
SET preserve_insertion_order = false;

EXPLAIN ANALYZE
SELECT l_orderkey, count(*)
FROM lineitem
GROUP BY l_orderkey;

RESET preserve_insertion_order;
RESET threads;
RESET memory_limit;
