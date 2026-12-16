-- ================================================================
-- M8 · E8.2 — Skew and parallel scaling in DuckDB
-- ================================================================
-- Question : Does a hot join key (~40% of fact rows share one key) slow down
--            a single-node parallel hash join, or does DuckDB scale it like a
--            uniform join? Compare 1 thread vs all threads.
-- Predict  : before running, decide what you expect:
--            - Uniform fact: join 20M rows to a 1,000-row dim (keys evenly
--              distributed). Expect near-linear speedup with threads.
--            - Skewed fact: 40% of rows have k = 1 (one hot key); remaining
--              keys spread over 1..999. In a distributed shuffle, one
--              reducer/bucket would be hot and dominate. In DuckDB's
--              morsel-driven single-node hash join, the tiny build table fits
--              in memory and probe input is still split into parallel morsels
--              -- predict whether the hot key actually hurts, and by how much.
-- Metric   : wall-clock Run Time from `.timer on` for 1 thread vs 12 threads,
--            plus EXPLAIN ANALYZE Total Time/Data Read for the skewed plan.
--            Also check resulting group sizes with GROUP BY k to confirm skew.
-- Lesson   : Join skew hurts most when one key must be processed by one
--            worker/bucket (distributed shuffle) or when a hot key explodes
--            output/sort. Single-node DuckDB parallelizes across input blocks
--            and builds a small hash table, so hot probe keys may scale fine;
--            the real cost is often build size/output rows. Distributed
--            engines still need skew-aware planning (BQ later: shuffle skew).
-- Run      : make duck-file FILE=sql/colstore/m8_e2_skew.sql
-- ================================================================

CREATE TEMP TABLE dim AS
SELECT i::BIGINT AS k FROM range(1000) t(i);

CREATE TEMP TABLE fact_uniform AS
SELECT i::BIGINT AS id, (i % 1000)::BIGINT AS k
FROM range(20000000) t(i);

CREATE TEMP TABLE fact_skew AS
SELECT i::BIGINT AS id,
       CASE WHEN i % 5 < 2 THEN 1 ELSE (i % 1000)::BIGINT END AS k
FROM range(20000000) t(i);

SELECT '=== 0) Confirm skew: top keys by row count ===' AS step;
SELECT 'uniform' AS shape, k, count(*) AS n
FROM fact_uniform GROUP BY k ORDER BY n DESC LIMIT 1;
SELECT 'skewed' AS shape, k, count(*) AS n
FROM fact_skew GROUP BY k ORDER BY n DESC LIMIT 1;

.timer on

SELECT '=== 1) Uniform join, 1 thread ===' AS step;
SET threads = 1;
SELECT sum(f.id) AS s FROM fact_uniform f JOIN dim d ON f.k = d.k;

SELECT '=== 2) Uniform join, 12 threads ===' AS step;
SET threads = 12;
SELECT sum(f.id) AS s FROM fact_uniform f JOIN dim d ON f.k = d.k;

SELECT '=== 3) Skewed join, 1 thread ===' AS step;
SET threads = 1;
SELECT sum(f.id) AS s FROM fact_skew f JOIN dim d ON f.k = d.k;

SELECT '=== 4) Skewed join, 12 threads ===' AS step;
SET threads = 12;
SELECT sum(f.id) AS s FROM fact_skew f JOIN dim d ON f.k = d.k;

.timer off

SELECT '=== 5) Skewed join plan (12 threads) ===' AS step;
EXPLAIN ANALYZE
SELECT sum(f.id) AS s FROM fact_skew f JOIN dim d ON f.k = d.k;
