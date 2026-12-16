# M5 · E5.5 — BigQuery later (deferred)

No BigQuery work in the core sandbox. When you revisit BQ, map the DuckDB
observations here to BigQuery's equivalents:

- **Column pruning / bytes scanned**: dry-run shows `totalBytesProcessed`;
  SELECT * vs a few columns changes billed bytes instead of PG pages.
- **Partition pruning**: check execution graph / job stats for partitions
  scanned; partition filter must be a direct predicate on the partition
  column (no functions/casts).
- **Clustering / zone maps**: clustered tables use block pruning; compare
  `INFORMATION_SCHEMA` job bytes scanned before/after clustering and with
  function-wrapped predicates.
- **BQ later**: same lessons as E5.1–E5.4; measure bytes, not wall-clock.
