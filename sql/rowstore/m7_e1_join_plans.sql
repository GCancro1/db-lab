-- ================================================================
-- M7 · E7.1 — Read join plans: Nested Loop, Hash Join, Merge Join, spill
-- ================================================================
-- Question : Why does the planner pick each join strategy, and what happens
--            when a Hash Join no longer fits in work_mem?
-- Predict  : - Selective lookup (one order + one customer) -> Nested Loop with
--              Index Scans: few rows, index seeks are cheap.
--            - lineitem ⋈ orders (6M x 1.5M) -> Hash/Parallel Hash Join:
--              sequential scans + hash build beat millions of index probes.
--            - Drop work_mem to 1MB -> hash spills into batches on disk
--              (Batches > 1, temp read/written in plan).
--            - Disable hash join -> Merge Join on the PK-sorted inputs
--              (Index Only Scans provide sorted order without a Sort node).
-- Metric   : EXPLAIN (ANALYZE, BUFFERS) -> join node, Hash Cond /
--            Merge Cond / Index Cond, loops, Batches/Memory/Disk, temp
--            read/written, Buffers, Execution Time.
-- Lesson   : Join strategy is chosen by cost from estimated input sizes,
--            available indexes/sort order, and memory. Hash joins don't need
--            an index on the join key; they need enough work_mem for the
--            build side.
-- Run      : make psql-file FILE=sql/rowstore/m7_e1_join_plans.sql
-- ================================================================

-- Print per-statement wall time and I/O syscall time in EXPLAIN.
\timing on
SET track_io_timing = on;

\echo === 1) Selective lookup -> Nested Loop + Index Scans
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.o_orderkey, o.o_orderdate, o.o_totalprice, c.c_name
FROM orders o
JOIN customer c ON c.c_custkey = o.o_custkey
WHERE o.o_orderkey = 123456;

\echo === 2) Two large tables -> Parallel Hash Join (default work_mem)
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem l
JOIN orders o ON l.l_orderkey = o.o_orderkey;

\echo === 3) work_mem = 1MB -> hash spills to batches on disk
SET work_mem = '1MB';
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem l
JOIN orders o ON l.l_orderkey = o.o_orderkey;
RESET work_mem;

\echo === 4) Hash join disabled -> Merge Join over PK-ordered Index Only Scans
SET work_mem = '1MB';
SET enable_hashjoin = off;
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lineitem l
JOIN orders o ON l.l_orderkey = o.o_orderkey;
RESET enable_hashjoin;
RESET work_mem;
