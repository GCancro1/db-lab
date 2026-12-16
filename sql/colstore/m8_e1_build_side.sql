-- ================================================================
-- M8 · E8.1 — DuckDB hash join: build/probe sides and memory spilling
-- ================================================================
-- Question : How do the two hash-join inputs differ, what happens with a big
--            build side, and what does memory_limit do?
-- Predict  : - lineitem (6M) ⋈ orders (1.5M): the smaller orders input should
--              be the hash-table build side (right input in DuckDB's plan);
--              the large lineitem side streams/probes. Only the join key
--              columns are read from Parquet.
--            - Joining lineitem to a synthetic 6M-row dimension on
--              l_orderkey makes the build side much larger (6M unique keys),
--              increasing build time/memory.
--            - Capping memory_limit to 32MB forces spilling to temp files;
--              the summary shows Data Written > 0 and Total Time grows.
-- Metric   : EXPLAIN ANALYZE -> input rows/projections at each Table Scan,
--            which side of Hash Join has how many rows, Summary Total Time /
--            Data Read / Data Written; watch Data Written when spilling.
-- Lesson   : Without indexes, join cost = bytes read + build-side size +
--            probe rows. Put the smaller side on the build side; keep joins
--            narrow; budget memory. Spilling trades memory for disk I/O.
-- Run      : make duck-file FILE=sql/colstore/m8_e1_build_side.sql
-- ================================================================

-- Must be set before any temp directory is used in this DuckDB session.
SET temp_directory = 'data/tmp';

SELECT '=== 1) lineitem (6M) joins orders (1.5M): smaller side builds ===' AS step;
EXPLAIN ANALYZE
SELECT count(*)
FROM lineitem_parquet l
JOIN orders o ON l.l_orderkey = o.o_orderkey;

SELECT '=== 2) Force a big build side: synthetic 6M-row dimension ===' AS step;
CREATE TEMP TABLE big_dim AS
SELECT i::BIGINT AS k FROM range(6000000) t(i);

EXPLAIN ANALYZE
SELECT count(*)
FROM lineitem_parquet l
JOIN big_dim b ON l.l_orderkey = b.k;

SELECT '=== 3) Cap memory_limit = 32MB; watch spill to temp_directory ===' AS step;
SET memory_limit = '32MB';
SET threads = 2;
SET preserve_insertion_order = false;

EXPLAIN ANALYZE
SELECT count(*)
FROM lineitem_parquet l
JOIN orders o ON l.l_orderkey = o.o_orderkey;

RESET preserve_insertion_order;
RESET threads;
RESET memory_limit;
